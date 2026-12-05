# Mini Heroku

A small GitOps platform for a home lab: test a service, ship an immutable image, and promote that same image from staging to production. The first milestone includes one Flask reference app, a GitHub Actions pipeline, a shared Helm chart, and two Flux release definitions. It does not modify any existing homelab services.

## Run the reference app

```bash
cd apps/hello
python3 -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
python -m unittest discover -s tests -v
gunicorn --bind 127.0.0.1:8080 app:app
```

Open `http://127.0.0.1:8080/` or check `/ready`. In Docker: `docker build -t mini-heroku-hello . && docker run --rm -p 127.0.0.1:8080:8080 mini-heroku-hello`.

## From Git to K3s

1. Push to `main`. CI runs service tests and a container smoke test, then scans and publishes the image to GHCR. Copy the digest reference printed in the successful job summary.
2. On an isolated K3s test cluster, bootstrap Flux against this repository under `clusters`. Bootstrap is what adds `clusters/flux-system/`; until then, the root Kustomization is intentionally incomplete.
3. For a private package, create a Kubernetes registry secret named `ghcr-pull` in each namespace after Flux creates them. Use a dedicated read-only package credential; never commit the secret or its source. For public images, remove the corresponding `imagePullSecrets` value instead.
4. Set `spec.values.image.reference` in `clusters/staging/release.yaml` to the full `ghcr.io/OWNER/REPO/hello@sha256:...` reference and set `spec.suspend: false`. Commit and push, then check `kubectl -n staging rollout status deployment/hello`. Review a PR promoting the identical digest in the production release.
5. Test without public ingress: `kubectl -n staging port-forward svc/hello 8080:80`, then open `http://127.0.0.1:8080/`.

## Rollback drill

After staging is healthy, set `spec.values.demoNotReady: true` on its release and commit it. Watch `kubectl -n staging get pods -w`: the new pod should remain unready while the old pod stays available. Check through the Service (a temporary port-forward can remain attached to one pod, so also inspect the Service's EndpointSlices). Revert the Git commit, wait for reconciliation, and record the time to a healthy rollout. Never run the drill in production.

## Next milestones

- Add a second app to test chart and pipeline reuse.
- Add Ansible provisioning, private HTTPS, and metrics/alerts.
- Add a PostgreSQL demo with a separate restore drill.

The app, registry workflow, and cluster deployment have different verification steps. A passing local app test does not mean CI or a live cluster rollout has been verified.
