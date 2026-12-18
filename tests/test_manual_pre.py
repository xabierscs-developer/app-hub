"""Regresiones de autorización y restauración; no contacta servicios externos."""
import http.server
import json
import os
from pathlib import Path
import subprocess
import threading
import unittest
import yaml

ROOT = Path(__file__).resolve().parents[1]
SHA = 'a' * 40
DIGEST = 'b' * 64
IMAGE = f'ghcr.io/xabierscs-developer/libreria-punto-aparte@sha256:{DIGEST}'


def workflow(name):
    return yaml.safe_load((ROOT / '.github/workflows' / name).read_text())


class DeploymentGuard(unittest.TestCase):
    def run_guard(self, **overrides):
        env = dict(os.environ, TARGET_ENV='pre', EVENT_NAME='workflow_dispatch',
                   WORKFLOW_REF='refs/heads/develop', REF_PROTECTED='true',
                   HUB_REF=SHA, CALLER='xabierscs-developer/libreria-punto-aparte', RUNNER_LABEL='ubuntu-latest', GIT_SHA=SHA,
                   GIT_REF='refs/heads/feature/dashboard', IMAGES=IMAGE,
                   ADMIN_API_URL='https://admin.invalid', SMOKE_BASE='https://pre.invalid',
                   DEPLOY_TOKEN='test-only', TS_CLIENT_ID='test-only', TS_CLIENT_SECRET='test-only')
        env.update(overrides)
        script = workflow('deploy.yaml')['jobs']['deploy']['steps'][0]['run']
        return subprocess.run(['bash', '-euo', 'pipefail', '-c', script],
                              env=env, capture_output=True).returncode

    def test_allowed_matrix(self):
        for branch in ['develop', 'feature/dashboard', 'fix/login', 'bugfix/api']:
            with self.subTest(branch=branch):
                self.assertEqual(self.run_guard(GIT_REF='refs/heads/' + branch), 0)
        for ref in ['refs/heads/develop', 'refs/heads/main', 'refs/tags/v1.2.3']:
            with self.subTest(ref=ref):
                self.assertEqual(self.run_guard(EVENT_NAME='push', WORKFLOW_REF=ref), 0)
        for ref in ['refs/heads/main', 'refs/tags/v1.2.3']:
            self.assertEqual(self.run_guard(TARGET_ENV='pro', EVENT_NAME='push', WORKFLOW_REF=ref), 0)

    def test_reject_unsafe_dispatch_and_production(self):
        cases = [dict(TARGET_ENV='pro'), dict(REF_PROTECTED='false'),
                 dict(WORKFLOW_REF='refs/heads/feature/dashboard'),
                 dict(GIT_REF='refs/heads/main'), dict(GIT_REF='refs/tags/v1.2.3'),
                 dict(GIT_REF='refs/heads/feature/../main'),
                 dict(GIT_REF='refs/heads/feature/x"'), dict(GIT_SHA='develop'),
                 dict(IMAGES='ghcr.io/xabierscs-developer/libreria-punto-aparte:develop'),
                 dict(HUB_REF='feature/scripts'), dict(CALLER='xabierscs-developer/spa-libreriapuntoaparte'),
                 dict(IMAGES=IMAGE+' '+IMAGE), dict(ADMIN_API_URL='http://admin.invalid'),
                 dict(SMOKE_BASE=''), dict(EVENT_NAME='pull_request'),
                 dict(DEPLOY_TOKEN=''), dict(TS_CLIENT_ID=''), dict(TS_CLIENT_SECRET=''),
                 dict(TARGET_ENV='pro', EVENT_NAME='push', WORKFLOW_REF='refs/heads/develop'),
                 dict(TARGET_ENV='pro', EVENT_NAME='push', WORKFLOW_REF='refs/tags/vbad'),
                 dict(TARGET_ENV='pro', EVENT_NAME='push', WORKFLOW_REF='refs/heads/main', RUNNER_LABEL='self-hosted')]
        for case in cases:
            with self.subTest(case=case):
                self.assertNotEqual(self.run_guard(**case), 0)


class SourceResolution(unittest.TestCase):
    def resolve(self, branch='feature/dashboard', ref='refs/heads/develop', protected=True,
                trusted_sha=SHA, event='workflow_dispatch', repo_id=1494161466, source_protected=True,
                repo='libreria-punto-aparte', backend='develop', backend_id=1494161466):
        script = workflow('resolve-source.yaml')['jobs']['resolve']['steps'][0]['with']['script']
        harness = '''
const config = JSON.parse(process.argv[1]);
process.env.SOURCE_REF = config.branch;
process.env.BACKEND_REF = config.backend;
const output = {};
const context = {eventName: config.event, ref: config.ref, sha: config.sha,
                 payload: {repository: {id: config.repo_id}},
                 repo: {owner: 'xabierscs-developer', repo: config.repo}};
const github = {rest: {repos: {
  get: async () => ({data: {id: config.backend_id}}),
  getBranch: async ({owner,repo,branch}) => {
    if (owner !== context.repo.owner || ![config.repo, 'libreria-punto-aparte'].includes(repo))
      throw Error('Origen incorrecto');
    const base = branch === 'develop';
    return {data: {protected: base ? config.protected : config.source_protected, name: branch,
                   commit: {sha: base ? config.trusted_sha : 'b'.repeat(40)}}};
  }
}}};
const core = {setOutput: (k,v) => output[k] = v,
              summary: {addHeading() {return this}, addTable() {return this}, async write() {}}};
'''
        config = dict(branch=branch, ref=ref, protected=protected,
                      trusted_sha=trusted_sha, sha=SHA, event=event, repo_id=repo_id,
                      source_protected=source_protected, repo=repo, backend=backend, backend_id=backend_id)
        result = subprocess.run(['node', '-e', harness + '\n(async()=>{\n' + script +
                                 '\nconsole.log(JSON.stringify(output));\n})().catch(()=>process.exit(1));',
                                 json.dumps(config)], capture_output=True, text=True)
        return result

    def test_resolves_exact_commit(self):
        for branch in ['develop', 'feature/a', 'fix/a', 'bugfix/a']:
            result = self.resolve(branch)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(json.loads(result.stdout), {'sha': SHA if branch == 'develop' else 'b'*40, 'ref': 'refs/heads/' + branch})

    def test_rejects_untrusted_refs(self):
        for branch in ['main', 'v1.2.3', SHA, 'owner:feature/a', 'refs/heads/develop', '', 'feature/a"',
                       'feature/../main', 'feature/a..b', 'feature/a//b', 'feature/.hidden',
                       'feature/a.lock', 'feature/a/', 'feature/a.']:
            self.assertNotEqual(self.resolve(branch).returncode, 0)
        self.assertNotEqual(self.resolve(protected=False).returncode, 0)
        self.assertNotEqual(self.resolve(ref='refs/heads/feature/a').returncode, 0)
        self.assertNotEqual(self.resolve(trusted_sha='c'*40).returncode, 0)

    def test_exact_repository_and_protected_backend(self):
        self.assertNotEqual(self.resolve(repo_id=1).returncode, 0)
        self.assertNotEqual(self.resolve(source_protected=False).returncode, 0)
        self.assertEqual(self.resolve(repo='libreria-punto-aparte', repo_id=1494161466).returncode, 0)
        args = dict(repo='spa-libreriapuntoaparte', repo_id=1494209414)
        self.assertEqual(json.loads(self.resolve(**args).stdout)['backend-sha'], SHA)
        self.assertNotEqual(self.resolve(**args, backend='main').returncode, 0)
        self.assertNotEqual(self.resolve(**args, backend_id=1).returncode, 0)

    def test_pr_and_push_use_event_commit(self):
        for event in ['pull_request', 'push']:
            result = self.resolve(event=event, ref='refs/pull/1/merge', protected=False)
            self.assertEqual(result.returncode, 0)
            self.assertEqual(json.loads(result.stdout)['sha'], SHA)


class ReleaseIdentity(unittest.TestCase):
    def test_restore_same_sha_creates_new_operation(self):
        requests = []

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_POST(self):
                body = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
                requests.append((self.headers['Idempotency-Key'], self.path, body))
                self.send_response(202)
                self.send_header('Location', f'http://127.0.0.1:{self.server.server_port}/operation')
                self.end_headers()

            def do_GET(self):
                self.send_response(200)
                self.end_headers()
                self.wfile.write(b'{"status":"succeeded"}')

            def log_message(self, *_):
                pass

        server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            env = dict(os.environ, ADMIN_API_URL=f'http://127.0.0.1:{server.server_port}',
                       DEPLOY_TOKEN='test-only', GIT_SHA=SHA, GIT_REF='refs/heads/develop',
                       DEPLOY_MODE='api', ROLLBACK_ON_FAILURE='0', SMOKE_URL='', RUN_URL='https://ci.invalid/runs/test')
            for run, image in [('100-1', IMAGE), ('100-1', IMAGE), ('101-1', IMAGE),
                               ('100-1', IMAGE.replace(DIGEST, 'c'*64))]:
                env['DEPLOY_REQUEST_ID'] = run
                result = subprocess.run(['bash', str(ROOT/'scripts/deploy.sh'), 'libreria', 'pre', image],
                                        env=env, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
            keys = [r[0] for r in requests]
            self.assertEqual(keys[0], keys[1])  # Retry of the same request.
            self.assertNotEqual(keys[0], keys[2])  # Restore in another run.
            self.assertNotEqual(keys[0], keys[3])  # Different image, same commit.
            self.assertTrue(all(r[1] == '/deployments/libreria:pre/releases' for r in requests))
            self.assertEqual(requests[0][2], {'image': IMAGE, 'gitSha': SHA, 'ref': 'refs/heads/develop',
                                             'runUrl': env['RUN_URL']})
            requests.clear()
            for run in ['100-1', '100-1', '101-1']:
                env['DEPLOY_REQUEST_ID'] = run
                result = subprocess.run(['bash', str(ROOT/'scripts/deploy.sh'), 'rollback', 'libreria', 'pre'],
                                        env=env, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(requests[0][0], requests[1][0])
            self.assertNotEqual(requests[0][0], requests[2][0])
            self.assertTrue(all(r[1] == '/deployments/libreria:pre/rollback' for r in requests))
        finally:
            server.shutdown()
            thread.join()
            server.server_close()


if __name__ == '__main__':
    unittest.main()
