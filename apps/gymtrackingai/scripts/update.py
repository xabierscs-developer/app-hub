#!/usr/bin/env python3
"""Check an immutable Compose release. Only --apply runs an update."""
import argparse
import base64
import json
import os
from pathlib import Path
import re
import subprocess
from urllib.parse import urlsplit


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def validate(model, stage):
    services = model['services']
    api = services['app']['environment']
    origin = urlsplit(api['APP_PUBLIC_URL'])
    require(origin.scheme == 'https' and origin.hostname and not origin.username
            and not origin.password and not origin.query and not origin.fragment
            and origin.path in ('', '/') and not origin.hostname.endswith('.example.com'),
            'Se necesita un origen HTTPS definitivo.')
    require(api['SESSION_COOKIE_NAME'] == f'gymtrackingai_{stage}_session'
            and api['COOKIE_SECURE'] == 'true', 'Cookie de sesión insegura.')
    require(api['SMTP_STARTTLS'] == 'true' and api['SMTP_AUTH'] == 'true'
            and all(api[k] for k in ('SMTP_HOST', 'SMTP_USERNAME', 'SMTP_FROM')),
            'Revisa SMTP y STARTTLS.')
    require(not any(k.endswith(('_API_KEY', '_PASSWORD', '_ENCRYPTION_KEY')) for k in api),
            'Usa archivos privados para los secretos del MIC.')
    for name in ('app', 'spa', 'postgres'):
        service = services[name]
        require(re.fullmatch(r'[^\s@]+@sha256:[a-f0-9]{64}', service['image']),
                f'Falta digest de {name}.')
        require(not service.get('ports') and 'ALL' in service['cap_drop']
                and not service.get('privileged') and service['user'].split(':')[0] not in ('root','0'),
                f'Exposición insegura en {name}.')
    require(model['networks']['back'].get('internal') and
            'edge' not in services['app']['networks'], 'Revisa el aislamiento de redes.')
    for name, spec in model['secrets'].items():
        path = Path(spec['file'])
        require(path.is_file() and not path.is_symlink() and path.stat().st_mode & 0o037 == 0
                and path.stat().st_gid == int(services['app']['group_add'][0])
                and path.stat().st_mode & 0o040, f'Revisa permisos de {name}.')
        value = path.read_bytes().strip()
        if name == 'outbox_encryption_key':
            require(len(base64.b64decode(value, validate=True)) == 32, 'Clave de correo no válida.')
        elif not name.endswith('_api_key'):
            require(len(value) >= (20 if name == 'db_password' else 1), f'Revisa {name}.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('stage', choices=['pre', 'pro'])
    parser.add_argument('envfile', type=Path)
    parser.add_argument('--apply', action='store_true')
    parser.add_argument('--backup', type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    command = ['docker', 'compose', '--env-file', str(args.envfile.resolve()), '-f', str(root/'compose.yaml')]
    if args.stage == 'pre':
        command += ['-f', str(root/'compose.pre.yaml')]
    env = {k: os.environ[k] for k in ('PATH','HOME','DOCKER_CONFIG','DOCKER_HOST','DOCKER_CONTEXT','XDG_RUNTIME_DIR') if k in os.environ}
    model = json.loads(subprocess.check_output(command+['config','--format','json'],env=env))
    require(model['name'] == 'gymtrackingai-'+args.stage, 'El entorno no coincide.')
    validate(model, args.stage)
    print('Configuración verificada para', model['name'])
    if args.apply:
        require(args.backup and args.backup.is_file() and args.backup.stat().st_size,
                'Es necesaria la copia previa verificada.')
        subprocess.run(command+['pull'], env=env, check=True)
        subprocess.run(command+['up','-d','--wait','--no-build'], env=env, check=True)


if __name__ == '__main__':
    main()
