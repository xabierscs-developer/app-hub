"""Comprueba todos los entornos declarados usando ejemplos y digests ficticios."""
import json
import os
from pathlib import Path
import subprocess

import yaml

root = Path(__file__).resolve().parents[1]
for manifest in sorted((root / "apps").glob("*/app.yaml")):
    app = yaml.safe_load(manifest.read_text())
    for name, env in app["environments"].items():
        directory = manifest.parent / env.get("dir", ".")
        variables = dict(os.environ, ENV=name)
        for image in env["images"]:
            variables[image["variable"]] = image["repo"] + "@sha256:" + "0" * 64
        args = ["docker", "compose", "--env-file", env["envFile"] + ".example"]
        for file in env["files"]:
            args.extend(["-f", file])
        print(app["id"], name, flush=True)
        config = subprocess.check_output([*args, "config", "--format", "json"],
                                         cwd=directory, env=variables)
        services = json.loads(config)["services"]
        if "spa" in services and not env.get("selfManaged"):
            published = {key for key, service in services.items() if service.get("ports")}
            if published - {"spa"}:
                raise SystemExit(f"Puertos fuera de spa en {manifest}: {published}")
