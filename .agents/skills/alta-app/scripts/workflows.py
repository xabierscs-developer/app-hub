"""Instala los dos workflows de CI/CD a partir del catálogo de App Hub."""
import argparse
from pathlib import Path
import re
import subprocess

import yaml

SKILL = Path(__file__).resolve().parents[1]
ROOT = SKILL.parents[2]


def render(app, component, revision):
    var = app["id"].upper().replace("-", "_") + "_" + component.upper() + "_IMAGE"
    images = {img["repo"] for env in app["environments"].values()
              for img in env["images"] if img["variable"] == var}
    if len(images) != 1:
        raise SystemExit(f"Se requiere una sola imagen para {var}")
    template = (ROOT / "docs/templates/ci-cd.yaml").read_text().split("\n", 1)[1]
    tests = (SKILL / "templates/ci" / f"{component}.yaml").read_text().rstrip()
    placeholder = '      - run: echo "TODO sustituir por los tests del proyecto" && exit 1'
    if placeholder not in template:
        raise SystemExit("Revisa el bloque de pruebas en docs/templates/ci-cd.yaml")
    workflow = template.replace(placeholder, tests).replace("ghcr.io/xabierscs-developer/<repo>", images.pop())
    workflow = workflow.replace("<app-id>", "'" + app["id"] + "'")
    workflow = workflow.replace("<app-hub-sha>", revision)
    if component == "spa":
        workflow = workflow.replace("java-kotlin", "javascript-typescript")
    if "<repo>" in workflow or "<app-id>" in workflow:
        raise SystemExit("Quedan variables pendientes en el workflow")
    yaml.safe_load(workflow)
    return workflow


def install(args):
    if not re.fullmatch("[a-z][a-z0-9]*(?:-[a-z0-9]+)*", args.id):
        raise SystemExit("Id inválido")
    app = yaml.safe_load((ROOT / "apps" / args.id / "app.yaml").read_text())
    if app["id"] != args.id or args.api.resolve() == args.spa.resolve():
        raise SystemExit("Comprueba el id y las rutas de los proyectos")
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    pending = {}
    for component, repo in (("api", args.api), ("spa", args.spa)):
        dest = repo / ".github/workflows/ci-cd.yaml"
        if not repo.is_dir() or dest.resolve() != repo.resolve() / ".github/workflows/ci-cd.yaml":
            raise SystemExit(f"Destino inválido en {repo}")
        content = render(app, component, revision)
        if dest.exists() and dest.read_text() == content:
            continue
        if dest.exists() or dest.with_suffix(".yml").exists():
            raise SystemExit(f"Ya existe CI/CD en {repo}. Revisa la integración")
        pending[dest] = content
    for dest, content in pending.items():
        dest.parent.mkdir(parents=True, exist_ok=True)
        with dest.open("x") as output:
            output.write(content)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("id")
    parser.add_argument("--api", type=Path, required=True)
    parser.add_argument("--spa", type=Path, required=True)
    install(parser.parse_args())
