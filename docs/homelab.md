# Homelab runbook

## 1. Bootstrap a dedicated cluster

Use a dedicated Linux VM or host. Leave existing Docker workloads and public ingress alone. If you already have a test K3s cluster, skip Ansible. Otherwise copy `infra/inventory.example.ini`, set the approved SSH target, and run:

```bash
ansible-playbook -i infra/inventory.ini infra/k3s.yml \
  -e mini_heroku_dedicated_host=true -e k3s_version='<official pinned K3s release>'
```

Review the playbook and replace the placeholders. Keep SSH and the Kubernetes API reachable only from your private network. The playbook does not export your admin kubeconfig, change firewall rules, or perform upgrades. Securely configure `kubectl` and confirm its context is the dedicated host before using Flux. The lab uses ClusterIP services and no public ingress.

From a trusted terminal, authenticate to GitHub and bootstrap Flux:

```bash
flux check --pre
flux bootstrap github --owner Terrich-hash --repository mini-heroku \
  --branch main --path clusters --personal
```

Flux creates `clusters/flux-system` as part of bootstrap. Until then the top-level Kustomization intentionally references a missing directory. Do not store a GitHub token or kubeconfig in Git. If using private GHCR packages, create the `ghcr-pull` secret separately in both namespaces with a dedicated read-only credential.

## 2. Ship one digest to staging

Copy the full digest reference from the green **Test and publish** GitHub Actions run. Choose the command for your package visibility:

```bash
python3 -m venv .venv
. .venv/bin/activate
pip install -r requirements-dev.txt
python scripts/promote.py staging hello 'ghcr.io/terrich-hash/mini-heroku/hello@sha256:<64-hex-digest>'
# Add --private if the package requires ghcr-pull.
```

Repeat for Echo using its own digest. Review, commit and push the staging changes. Then check `flux get helmreleases -A` and `kubectl -n staging rollout status deployment/hello`. Open the service privately:

```bash
kubectl -n staging port-forward svc/hello 8080:80
curl http://127.0.0.1:8080/ready
```

Run the curl command in another terminal. For remote access use a private SSH tunnel or your existing Tailscale network; no public port forwarding is needed.

## 3. Promote the identical image

After staging passes, run `python scripts/promote.py production hello` and repeat for Echo. The script copies staging's digest and pull-secret policy, not a mutable tag. Open a PR and verify the staging results before merging. Production activates only after that merge. To reverse a bad GitOps change, revert the promotion commit in Git rather than manually editing the live Deployment.

## 4. Observe it and practice recovery

- **CI rollback:** Open a green workflow's run summary for the measured recovery. In the disposable cluster, a bad staging rollout never became ready; probes through the Service confirmed healthy responses before rollback. This is a sampled check, not a zero-downtime guarantee.
- **Home rollback:** In the staging HelmRelease only, set `spec.values.demoNotReady: true`, commit it, watch the old pod keep serving, and revert the commit promptly. If Helm is still waiting for the failed upgrade, wait for its configured timeout and reconcile before timing recovery.
- **Restore:** Run `bash scripts/restore-drill.sh` on a Docker machine. It starts temporary PostgreSQL containers without host ports, backs up a demo row, restores into a fresh instance, and cleans up. No production backups are created or modified.
- **Monitoring:** Once all four endpoints are live, apply `kubectl apply -f monitoring/probes.yaml`. The blackbox exporter has a NetworkPolicy limiting its probes to the demo pods and DNS; use a CNI that enforces it and do not expose the exporter. Query readiness at `kubectl -n mini-monitoring port-forward svc/mini-prometheus 9090:9090`. Prometheus shows the alert in its **Alerts** view after sustained failure; notification routing is not enabled. For Grafana, add this Prometheus data source using a URL reachable from your Grafana server, then import `monitoring/grafana-dashboard.json`. Metrics use short-lived storage and monitor synthetic uptime and latency, not application request volume.
