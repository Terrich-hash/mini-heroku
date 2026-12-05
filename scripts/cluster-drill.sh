#!/usr/bin/env bash
# CI-only: never accepts an arbitrary Kubernetes context.
set -euo pipefail

commit=${1:?Expected the image tag}
artifacts=${2:-dist}
context=kind-mini-heroku-ci
[ "$(kubectl config current-context)" = "$context" ] || {
  echo "Refusing to run outside $context." >&2
  exit 1
}
kubectl -n staging get deployment hello >/dev/null 2>&1 && {
  echo "Refusing to reuse a cluster with a staging hello deployment." >&2
  exit 1
}

for app in hello echo; do
  image="mini-heroku/$app:$commit"
  docker load -i "$artifacts/$app.tar"
  kind load docker-image --name mini-heroku-ci "$image"
  helm lint charts/service --strict --set-string "image.reference=$image"
done

for env in staging production; do
  kubectl kustomize "clusters/$env" >/dev/null
  for app in hello echo; do
    helm upgrade --install "$app" charts/service --create-namespace -n "$env" \
      --set-string "image.reference=mini-heroku/$app:$commit" --wait --timeout 120s
  done
done

http_from_echo() {
  local ns=$1 app=$2 path=$3 expected=$4
  kubectl -n "$ns" exec deploy/echo -- python -c '
import json, sys, urllib.request
with urllib.request.urlopen(sys.argv[1], timeout=3) as response:
    payload = json.load(response)
assert payload[sys.argv[2]] == sys.argv[3], payload
' "http://$app.$ns.svc.cluster.local$path" "${5:-service}" "$expected"
}

for env in staging production; do
  http_from_echo "$env" hello / hello
  http_from_echo "$env" echo '/?message=promotion-ok' promotion-ok message
done

for app in hello echo; do
  image_id() {
    kubectl -n "$1" get pod -l "app.kubernetes.io/instance=$app" \
      -o 'jsonpath={.items[0].status.containerStatuses[0].imageID}'
  }
  staging_id=$(image_id staging)
  production_id=$(image_id production)
  [ -n "$staging_id" ] && [ "$staging_id" = "$production_id" ]
  printf '%s staged and promoted the same image ID: %s\n' "$app" "$staging_id"
done

helm upgrade hello charts/service -n staging \
  --set-string "image.reference=mini-heroku/hello:$commit" --set demoNotReady=true

# Wait until the bad version has started, then prove it cannot become ready.
kubectl -n staging wait --for=condition=PodScheduled pod \
  -l app.kubernetes.io/instance=hello --timeout=60s
set +e
rollout=$(kubectl -n staging rollout status deploy/hello --timeout=20s 2>&1)
result=$?
set -e
printf '%s\n' "$rollout"
if [ "$result" -eq 0 ] || [[ "$rollout" != *"timed out"* ]]; then
  echo "Expected an unready rollout to time out." >&2
  exit 1
fi
kubectl -n staging get pods -l app.kubernetes.io/instance=hello -o json | python3 -c '
import json, sys
pods = json.load(sys.stdin)["items"]
states = {next((c["status"] for c in p["status"].get("conditions", []) if c["type"] == "Ready"), "Unknown") for p in pods}
assert {"True", "False"} <= states, states
'
http_from_echo staging hello /ready ready status
http_from_echo production hello /ready ready status

start=$SECONDS
helm rollback hello 1 -n staging --wait --timeout 120s
kubectl -n staging rollout status deploy/hello --timeout=90s
http_from_echo staging hello /ready ready status
printf 'Recovery after bad staging rollout: %ss\n' "$((SECONDS - start))" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"

# Test the monitoring stack against real Services in this disposable cluster.
kubectl apply -f monitoring/probes.yaml
kubectl -n mini-monitoring rollout status deploy/mini-blackbox --timeout=120s
kubectl -n mini-monitoring rollout status deploy/mini-prometheus --timeout=120s
for attempt in $(seq 1 25); do
  if kubectl -n staging exec deploy/echo -- python -c '
import json, urllib.parse, urllib.request
url = "http://mini-prometheus.mini-monitoring.svc.cluster.local:9090/api/v1/query?"
query = urllib.parse.urlencode({"query": "probe_success"})
with urllib.request.urlopen(url + query, timeout=3) as response:
    rows = json.load(response)["data"]["result"]
assert len(rows) == 4 and all(r["value"][1] == "1" for r in rows), rows
'; then
    echo "Prometheus confirmed four healthy service endpoints." | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
    break
  fi
  [ "$attempt" -lt 25 ] || exit 1
  sleep 3
done
