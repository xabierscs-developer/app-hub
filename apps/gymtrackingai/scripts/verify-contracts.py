#!/usr/bin/env python3
"""Check canonical and vendored contracts when all repositories are adjacent."""
from pathlib import Path
import hashlib
import json

app = Path(__file__).resolve().parents[1]
workspace = app.parents[2]
canonical = (app / 'openapi.yaml').read_bytes()
for path in (
    workspace / 'mic-gymtrackingai/src/test/resources/openapi.yaml',
    workspace / 'spa-gymtrackingai/api/openapi.yaml',
):
    if path.read_bytes() != canonical:
        raise SystemExit(f'Contract differs: {path}')
config = json.loads((workspace / 'spa-gymtrackingai/api-contract.json').read_text())
assert config['specSha256'] == hashlib.sha256(canonical).hexdigest()
print('Canonical OpenAPI, backend fixture, frontend copy and SHA-256 match.')
