#!/usr/bin/env python3
"""Exercise the non-mutating release validator with disposable files."""
import base64
import os
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as directory:
    for stage in ('pro', 'pre'):
        env = (root / f'.env.{stage}.example').read_text()
        replacements = {
            'REPLACE_WITH_BUILT_DIGEST': 'a' * 64,
            '/srv/secrets': directory,
            'SECRETS_GID=20000': f'SECRETS_GID={os.getgid()}',
            '.example.com': '.example.test',
            'SMTP_HOST=': 'SMTP_HOST=mx.example.test',
            'SMTP_USERNAME=': 'SMTP_USERNAME=test',
            'SMTP_FROM=': 'SMTP_FROM=test@example.test',
        }
        for key, value in replacements.items():
            env = env.replace(key, value)
        folder = Path(directory) / stage / 'gymtrackingai'
        folder.mkdir(parents=True)
        for name in ('smtp_password', 'outbox_encryption_key', 'db_password',
                     'openai_api_key', 'deepseek_api_key'):
            path = folder / name
            path.write_bytes(b'' if name.endswith('_api_key') else base64.b64encode(os.urandom(32)))
            path.chmod(0o440)
        dotenv = Path(directory) / 'env'
        for change in (None, ('https:', 'http:'), ('SMTP_AUTH=true', 'SMTP_AUTH=false'),
                       ('a' * 64, 'latest'), ('SECRETS_GID=', 'SECRETS_GID=123')):
            dotenv.write_text(env if change is None else env.replace(*change))
            result = subprocess.run([sys.executable, root/'scripts/update.py', stage, dotenv],
                                    capture_output=True, check=False)
            if result.returncode != (0 if change is None else 1) or b'Traceback' in result.stderr:
                raise SystemExit(f'Validation failed for {stage} case {change}')
        print(f'{stage} verified with four negative controls')
