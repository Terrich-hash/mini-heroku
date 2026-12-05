"""Pin a staging image or copy its exact digest to production; never deploy directly."""
import argparse
import re
from pathlib import Path

import yaml

APPS = {"hello": "release.yaml", "echo": "echo.yaml"}
ROOT = Path(__file__).resolve().parents[1]


def release_path(root, environment, app):
    return root / "clusters" / environment / APPS[app]


def validate_reference(image, app):
    if not isinstance(image, str) or not re.fullmatch(
        rf"ghcr\.io/[a-z0-9][a-z0-9-]*/[a-z0-9][a-z0-9._-]*/{app}@sha256:[0-9a-f]{{64}}",
        image,
    ):
        raise ValueError(f"expected a full GHCR sha256 reference for the {app} image")
    return image


def set_release(root, app, env, image=None, private=False):
    if env == "production":
        if image is not None:
            raise ValueError("production only accepts the digest already pinned in staging")
        staging = yaml.safe_load(release_path(root, "staging", app).read_text())["spec"]
        if staging["suspend"]:
            raise ValueError("activate and verify staging first")
        image = staging["values"]["image"]["reference"]
        pull_secrets = staging["values"].get("imagePullSecrets", [])
    else:
        pull_secrets = [{"name": "ghcr-pull"}] if private else []
    reference = validate_reference(image, app)
    path = release_path(root, env, app)
    manifest = yaml.safe_load(path.read_text())
    manifest["spec"]["suspend"] = False
    manifest["spec"]["values"]["image"]["reference"] = reference
    manifest["spec"]["values"]["imagePullSecrets"] = pull_secrets
    path.write_text(yaml.safe_dump(manifest, sort_keys=False))
    return f"{path.relative_to(root)}: {reference}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("environment", choices=["staging", "production"])
    parser.add_argument("app", choices=sorted(APPS))
    parser.add_argument("image", nargs="?", help="full GHCR digest, required in staging")
    parser.add_argument("--private", action="store_true", help="use the ghcr-pull secret in staging")
    args = parser.parse_args()
    try:
        if args.environment == "production" and args.private:
            raise ValueError("production inherits the staging pull policy")
        print(set_release(ROOT, args.app, args.environment, args.image, args.private))
    except ValueError as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
