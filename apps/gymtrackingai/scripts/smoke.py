#!/usr/bin/env python3
"""Read-only smoke of the initial same-origin deployment; no external dependencies."""
import json
import sys
from urllib.error import HTTPError
from urllib.request import Request, urlopen

base = (sys.argv[1] if len(sys.argv) > 1 else 'http://127.0.0.1:13000').rstrip('/')


def request(path, method='GET'):
    req = Request(base + path, method=method)
    try:
        response = urlopen(req, timeout=15)
    except HTTPError as error:
        response = error
    with response:
        return response.status, response.headers, response.read()


status, headers, body = request('/api/v1/system/info')
assert status == 200
assert 'no-store' in headers['Cache-Control']
assert headers['X-Request-Id']
info = json.loads(body)
assert set(info) == {'application', 'version', 'implementationStage', 'registrationOpen', 'aiEnabled'}
assert info['application'] == 'gymtrackingai'
if '--existing' not in sys.argv:
    assert not info['registrationOpen'] and not info['aiEnabled']
assert request('/api/v1/me/exports')[0] == 401
assert request('/api/v1/workouts')[0] == 401
assert request('/api/v1/workouts', 'POST')[0] == 403
assert request('/actuator/health')[0] == 404
assert request('/healthz')[0] == 200
for route in ('/', '/estado', '/perfil', '/privacidad', '/ia', '/entrenar'):
    status, headers, body = request(route)
    assert status == 200 and 'text/html' in headers['Content-Type']
    if base.startswith('https://'):
        assert 'max-age=' in headers['Strict-Transport-Security']
        assert "frame-ancestors 'none'" in headers['Content-Security-Policy']
        assert headers['X-Content-Type-Options'] == 'nosniff'
        assert headers['Referrer-Policy'] == 'no-referrer'
    assert b'id="root"' in body
print('Smoke OK: API, no-store, closed routes, CSRF, private Actuator, nginx and React.')
