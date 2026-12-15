#!/usr/bin/env python3
"""Valida apps/*/app.yaml contra apps/app.schema.json y comprueba coherencia con Compose."""
from graphlib import CycleError, TopologicalSorter
import json
import pathlib
import sys

import yaml
from jsonschema import Draft202012Validator

root = pathlib.Path(__file__).resolve().parent.parent
schema = json.loads((root / "apps" / "app.schema.json").read_text(encoding="utf-8"))
validator = Draft202012Validator(schema)
errors = 0
ids = set()
projects = set()
dependencies = {}
for path in sorted((root / "apps").glob("*/app.yaml")):
    doc = yaml.safe_load(path.read_text(encoding="utf-8"))
    for err in sorted(validator.iter_errors(doc), key=lambda e: list(e.path)):
        print(f"{path}: {'/'.join(map(str, err.path))}: {err.message}")
        errors += 1
    if errors and not isinstance(doc, dict):
        continue
    if doc.get("id") in ids:
        print(f"{path}: id duplicado {doc['id']}")
        errors += 1
    ids.add(doc.get("id"))
    dependencies[doc.get("id")] = doc.get("dependsOn", [])
    for env_name, env in (doc.get("environments") or {}).items():
        project = env.get("project")
        if project in projects:
            print(f"{path}: proyecto Compose duplicado {project}")
            errors += 1
        projects.add(project)
        base = path.parent / env.get("dir", ".")
        for f in env.get("files", []):
            if not (base / f).is_file():
                print(f"{path}: {env_name}: falta el fichero {f}")
                errors += 1
        compose_text = "".join(
            (base / f).read_text(encoding="utf-8") for f in env.get("files", []) if (base / f).is_file()
        )
        for img in env.get("images", []):
            if "${" + img["variable"] not in compose_text:
                print(f"{path}: {env_name}: {img['variable']} no se usa en Compose")
                errors += 1
        example = base / (env.get("envFile", "") + ".example")
        if not example.is_file():
            print(f"{path}: {env_name}: falta {example.name}")
            errors += 1
        for svc in env.get("health", {}).get("services", []):
            if f"\n  {svc}:" not in compose_text:
                print(f"{path}: {env_name}: servicio de salud {svc} no existe en Compose")
                errors += 1
    if not (path.parent / "compose.yaml").is_file():
        print(f"{path}: falta compose.yaml")
        errors += 1
for app, required in dependencies.items():
    for unknown in set(required) - ids:
        print(f"{app}: dependencia desconocida {unknown}")
        errors += 1
try:
    TopologicalSorter(dependencies).prepare()
except CycleError as exc:
    print(f"Ciclo de dependencias: {exc.args[1]}")
    errors += 1
if not ids:
    print("no se ha encontrado ningún app.yaml")
    errors += 1
print(f"{len(ids)} aplicación(es) validadas, {errors} error(es)")
sys.exit(1 if errors else 0)
