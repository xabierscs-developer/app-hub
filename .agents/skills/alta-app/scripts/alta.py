"""Alta de un par Spring + TypeScript y sincronización desde App Hub."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

import yaml

SKILL = Path(__file__).resolve().parents[1]
ROOT = SKILL.parents[2]
JAR_SHA = "5790e99b92fb0d3c423aebe524222fbb7b835e7088bafcc4f241f93f73845b00"
OWNER = "xabierscs-developer"


class CatalogDumper(yaml.SafeDumper):
    def increase_indent(self, flow=False, indentless=False):
        return super().increase_indent(flow, False)


def init(args):
    app = args.id
    if not (1024 <= args.pre <= 65535 and 1024 <= args.pro <= 65535 and args.pre != args.pro):
        raise SystemExit("Elige dos puertos distintos entre 1024 y 65535")
    for path in (ROOT / "apps").glob("*/app.yaml"):
        if yaml.safe_load(path.read_text())["id"] == app:
            raise SystemExit(f"Id ya registrado en {path}")
    for repo in (args.api_repo, args.spa_repo):
        if repo and not re.fullmatch("[a-z0-9][a-z0-9._-]*/[a-z0-9][a-z0-9._-]*", repo):
            raise SystemExit("Repositorio esperado en minúsculas: propietario/nombre")
    api = args.api_repo or f"{OWNER}/mic-{app}"
    spa = args.spa_repo or f"{OWNER}/spa-{app}"
    if api == spa:
        raise SystemExit("Se requieren dos repositorios diferentes")
    var = app.upper().replace("-", "_")
    dest = ROOT / "apps" / app
    dest.mkdir()
    for template in (SKILL / "templates").glob("*.yaml"):
        content = template.read_text().replace("@id@", app).replace("@VAR@", var)
        (dest / template.name).write_text(content)
    catalog = {"id": app, "name": args.name, "repo": api,
               "dependsOn": [], "environments": {}}
    for env, port in (("pre", args.pre), ("pro", args.pro)):
        images = [{"repo": f"ghcr.io/{repo}", "variable": f"{var}_{kind}_IMAGE"}
                  for repo, kind in ((api, "API"), (spa, "SPA"))]
        catalog["environments"][env] = {
            "project": f"{app}-{env}", "dir": ".",
            "files": ["compose.yaml"] + (["compose.pre.yaml"] if env == "pre" else []),
            "envFile": f".env.{env}", "autostart": env == "pro", "capabilities": ["pause"],
            "images": images, "health": {"services": ["app", "spa"], "timeoutSeconds": 180},
        }
        (dest / f".env.{env}.example").write_text(
            f"ENV={env}\nAPP_PORT={port}\n{var}_API_IMAGE=\n{var}_SPA_IMAGE=\n")
    (dest / "app.yaml").write_text(yaml.dump(catalog, Dumper=CatalogDumper, sort_keys=False, allow_unicode=True))


def fingerprint(folder):
    digest = hashlib.sha256()
    for path in sorted(folder.rglob("*")):
        if path.is_symlink():
            raise SystemExit(f"Enlace inesperado: {path}")
        if path.is_file():
            digest.update(str(path.relative_to(folder)).encode() + b"\0")
            digest.update(hashlib.sha256(path.read_bytes()).digest())
    return digest.hexdigest()


def sync(args):
    if hashlib.sha256(args.jar.read_bytes()).hexdigest() != JAR_SHA:
        raise SystemExit("Se requiere el JAR oficial 7.28.0")
    spec = ROOT / "apps" / args.id / "openapi.yaml"
    data = spec.read_bytes()
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    source = str(spec.relative_to(ROOT))
    if subprocess.check_output(["git", "show", f"{revision}:{source}"], cwd=ROOT) != data:
        raise SystemExit("Confirma el contrato en Git antes de sincronizar")
    if args.api.resolve() == args.spa.resolve():
        raise SystemExit("Indica dos proyectos distintos")
    targets = [
        (args.api, "spring", "src/main/java/hub/contract",
         "interfaceOnly=true,skipDefaultInterface=true,useSpringBoot3=true,useTags=true,"
         "apiPackage=hub.contract.api,modelPackage=hub.contract.model,annotationLibrary=none,"
         "documentationProvider=none,openApiNullable=false"),
        (args.spa, "typescript-fetch", "src/generated/app-hub", "modelPropertyNaming=original"),
    ]
    with tempfile.TemporaryDirectory() as tmp:
        pending = []
        for repo, generator, relative, options in targets:
            dest = repo / relative
            lock = repo / "app-hub-contract.json"
            if not repo.is_dir() or dest.resolve() != repo.resolve() / relative or lock.is_symlink():
                raise SystemExit(f"Destino inválido: {repo}")
            if lock.exists():
                old = json.loads(lock.read_text())
                if old["source"] != source or old["generator"] != generator or old["hash"] != fingerprint(dest):
                    raise SystemExit(f"Revisa cambios locales en {repo}")
            elif dest.exists():
                raise SystemExit(f"Destino ocupado: {dest}")
            out = Path(tmp) / generator
            subprocess.run(["java", "-jar", str(args.jar), "generate", "-g", generator,
                            "-i", str(spec), "-o", str(out), "--additional-properties",
                            options + ",hideGenerationTimestamp=true", "--global-property",
                            "apiTests=false,modelTests=false,apiDocs=false,modelDocs=false"], check=True)
            generated = out / relative if generator == "spring" else out
            if generator == "typescript-fetch":
                generated = Path(tmp) / "client"
                generated.mkdir()
                for path in out.rglob("*.ts"):
                    target = generated / path.relative_to(out)
                    target.parent.mkdir(parents=True, exist_ok=True)
                    path.rename(target)
            if not any(generated.rglob("*.java" if generator == "spring" else "*.ts")):
                raise SystemExit(f"Sin fuentes para {generator}")
            metadata = dict(source=source, revision=revision, generator=generator,
                            version="7.28.0", hash=fingerprint(generated))
            pending.append((generated, dest, lock, metadata))
        for generated, dest, lock, metadata in pending:
            if dest.exists():
                shutil.rmtree(dest)
            shutil.copytree(generated, dest)
            lock.write_text(json.dumps(metadata, indent=2) + "\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("id")
    commands = parser.add_subparsers(required=True)
    create = commands.add_parser("init")
    create.add_argument("--name", required=True)
    for env in ("pre", "pro"):
        create.add_argument("--" + env, type=int, required=True)
    create.add_argument("--api-repo")
    create.add_argument("--spa-repo")
    create.set_defaults(run=init)
    update = commands.add_parser("sync")
    for key in ("api", "spa", "jar"):
        update.add_argument("--" + key, type=Path, required=True)
    update.set_defaults(run=sync)
    args = parser.parse_args()
    if not re.fullmatch("[a-z][a-z0-9]*(?:-[a-z0-9]+)*", args.id):
        parser.error("Usa un id en minúsculas con guiones, empezando por letra")
    args.run(args)
