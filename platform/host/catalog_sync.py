#!/usr/bin/env python3
"""Actualiza el checkout de App Hub solo tras la validación del SHA en GitHub."""
import http.client
import json
import os
from pathlib import Path
import subprocess
import urllib.parse
import urllib.request

ROOT = Path(os.getenv("PLATFORM_ROOT", "/srv/platform"))
STATE = Path("/var/lib/platform-catalog/applied")
TOKEN = Path(os.getenv("EXECUTOR_TOKEN_FILE", "/srv/secrets/pro/appadministration/executor_token"))
BRANCH = os.getenv("CATALOG_BRANCH", "develop")
REPO = "xabierscs-developer/app-hub"


def command(*args):
    return subprocess.check_output(args, cwd=ROOT, text=True, timeout=90).strip()


def approved(sha):
    query = urllib.parse.urlencode(dict(branch=BRANCH, event="push", head_sha=sha))
    url = f"https://api.github.com/repos/{REPO}/actions/workflows/validate.yaml/runs?{query}"
    with urllib.request.urlopen(url, timeout=15) as response:
        runs = json.load(response)["workflow_runs"]
    if not runs:
        return False
    latest = runs[0]
    return (latest["head_sha"] == sha and latest["head_branch"] == BRANCH
            and latest["event"] == "push" and latest["conclusion"] == "success")


def reload_executor():
    # Contacto directo por el bridge local, sin publicar puertos ni enviar el token a GitHub.
    container = command("docker", "ps", "-q", "--filter", "label=com.docker.compose.project=appadministration",
                        "--filter", "label=com.docker.compose.service=executor")
    if len(container.splitlines()) != 1:
        raise RuntimeError("Se necesita un único executor activo")
    networks = json.loads(command("docker", "inspect", "-f", "{{json .NetworkSettings.Networks}}", container))
    ip = networks[os.getenv("PLAT_NETWORK", "plat")]["IPAddress"]
    if not ip:
        raise RuntimeError("Executor sin IPv4")
    conn = http.client.HTTPConnection(ip, 8091, timeout=15)
    try:
        conn.request("POST", "/v1/catalog/reload", body=b"",
                     headers={"Authorization": "Bearer " + TOKEN.read_text().strip()})
        response = conn.getresponse()
        if response.status != 200:
            raise RuntimeError(f"Recarga rechazada (HTTP {response.status})")
        result = json.load(response)
        print(f"Catálogo actualizado con {result['apps']} apps y {result['deployments']} despliegues")
    finally:
        conn.close()


def sync():
    if command("git", "branch", "--show-current") != BRANCH:
        raise RuntimeError(f"El checkout debe estar en {BRANCH}")
    if command("git", "status", "--porcelain", "--untracked-files=no"):
        raise RuntimeError("Hay cambios locales en archivos versionados")
    command("git", "fetch", "--no-tags", "origin", BRANCH)
    sha = command("git", "rev-parse", "FETCH_HEAD")
    current = command("git", "rev-parse", "HEAD")
    if current == sha and STATE.exists() and STATE.read_text().strip() == sha:
        return
    if not approved(sha):
        print(f"Sin validación satisfactoria de {sha}. Se conserva el catálogo")
        return
    if current != sha:
        command("git", "merge-base", "--is-ancestor", current, sha)
        command("git", "merge", "--ff-only", "--no-overwrite-ignore", sha)
    # Si falla la recarga, el siguiente ciclo vuelve a intentarlo incluso con HEAD actualizado.
    reload_executor()
    STATE.write_text(sha + "\n")


if __name__ == "__main__":
    sync()
