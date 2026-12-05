# Mini Heroku

A small GitOps platform for a home lab. Two different Flask services run through the same pipeline, Helm chart, and staging-to-production promotion process.

```text
hello + echo → tests → build once → container smoke test + Trivy
             → disposable Kubernetes integration + recovery drills
             → publish the exact validated images to GHCR
             → staging Flux release → review a PR for production
```

- **Hello** returns a greeting; **Echo** returns a supplied message. Each has separate liveness and readiness endpoints.
- **CI** promotes the same Docker image through the checks and publishing job. It records the digest for each service in the run summary.
- **Release drill** verifies both services, promotes the same two image IDs across namespaces, rejects an intentionally unready staging rollout, and measures rollback recovery.
- **Restore drill** backs up a seeded PostgreSQL database, restores to a separate clean container, and verifies the restored record.
- **Operations** includes a restricted Prometheus probe stack, a Grafana dashboard, and an Ansible playbook for an explicitly dedicated K3s host.

## Try an app locally

```bash
cd apps/echo
python3 -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
python -m unittest discover -s tests -v
gunicorn --bind 127.0.0.1:8080 app:app
# In another terminal:
curl 'http://127.0.0.1:8080/?message=Mini%20Heroku'
```

## Deploy to your own cluster

Start with the [homelab runbook](docs/homelab.md). Both Flux environments are suspended until you pin a digest and explicitly activate them. CI uses a disposable kind cluster; a green run does **not** install or deploy anything on your server. Use the [Actions tab](https://github.com/Terrich-hash/mini-heroku/actions) for workflow results and release digests.

## Onboard another demo app

Add `apps/<name>/` with its Dockerfile and tests. Listen on port 8080; serve `/health` for liveness and `/ready` for readiness. Start from one of the existing Flux releases for each namespace (keep it suspended), add the file to its Kustomization, and list the service in the CI matrix and promotion tool. The Helm chart and release logic stay the same. Extend the integration and probe target list if the new service should be part of the demo.
