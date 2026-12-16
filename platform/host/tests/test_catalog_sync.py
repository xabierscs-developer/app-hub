import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import catalog_sync as job


class SyncTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        base = Path(temp.name)
        self.origin = base / "origin"
        self.root = base / "host"
        self.state = base / "applied"
        self.git("init", "-b", "develop", str(self.origin), cwd=base)
        self.commit("uno")
        self.git("clone", str(self.origin), str(self.root), cwd=base)
        settings = patch.multiple(job, ROOT=self.root, STATE=self.state, BRANCH="develop")
        settings.start()
        self.addCleanup(settings.stop)

    def git(self, *args, cwd=None):
        subprocess.run(["git", "-c", "user.name=Test", "-c", "user.email=test@example.org", *args],
                       cwd=cwd or self.origin, check=True, capture_output=True)

    def commit(self, value):
        (self.origin / "catalog").write_text(value)
        self.git("add", "catalog")
        self.git("commit", "-m", value)

    @patch.object(job, "reload_executor")
    @patch.object(job, "approved")
    def test_validation_retry_and_idempotence(self, approved, reload):
        self.commit("dos")
        approved.return_value = False
        job.sync()
        self.assertEqual((self.root / "catalog").read_text(), "uno")
        reload.assert_not_called()
        approved.return_value = True
        reload.side_effect = [RuntimeError("offline"), None]
        with self.assertRaises(RuntimeError):
            job.sync()
        self.assertFalse(self.state.exists())
        self.assertEqual((self.root / "catalog").read_text(), "dos")
        job.sync()
        job.sync()
        self.assertEqual(reload.call_count, 2)
        self.assertEqual(self.state.read_text().strip(), job.command("git", "rev-parse", "HEAD"))

    @patch.object(job.urllib.request, "urlopen")
    def test_only_successful_push_of_exact_commit(self, urlopen):
        run = dict(head_sha="abc", head_branch="develop", event="push", conclusion="success")
        for change in ({}, {"head_sha": "other"}, {"head_branch": "other"},
                       {"event": "pull_request"}, {"conclusion": "failure"}, {"conclusion": None}):
            payload = json.dumps({"workflow_runs": [dict(run, **change)]})
            urlopen.return_value = io.BytesIO(payload.encode())
            self.assertEqual(job.approved("abc"), not change)

    def test_local_changes(self):
        (self.root / "catalog").write_text("local")
        with self.assertRaisesRegex(RuntimeError, "cambios locales"):
            job.sync()

    @patch.object(job, "command", side_effect=["123", '{"plat":{"IPAddress":"172.18.0.2"}}'])
    @patch.object(job.http.client, "HTTPConnection")
    def test_reload(self, connection, command):
        token = self.root / "token"
        token.write_text("test\n")
        client = connection.return_value
        client.getresponse.return_value.status = 200
        client.getresponse.return_value.read.return_value = b'{"apps":2,"deployments":4}'
        with patch.object(job, "TOKEN", token), patch.dict(os.environ, PLAT_NETWORK="plat"):
            job.reload_executor()
        client.request.assert_called_once_with("POST", "/v1/catalog/reload", body=b"",
                                               headers={"Authorization": "Bearer test"})
