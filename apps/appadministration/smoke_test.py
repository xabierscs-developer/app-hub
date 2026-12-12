"""Exercise the Linux images with isolated Compose projects and temporary data."""

import http.cookiejar
import json
import os
from pathlib import Path
import secrets
import socket
import subprocess
import tempfile
import time
import urllib.request
import uuid


def docker(*arguments, **options):
    result = subprocess.run(
        ["docker", *arguments], check=True, text=True, capture_output=True,
        timeout=360, **options,
    )
    return result.stdout.strip()


def run():
    directory = Path(__file__).resolve().parent
    name = "admin-smoke-" + uuid.uuid4().hex[:10]
    catalog_volume = name + "-catalog"
    helper = name + "-copy"
    managed_prefix = name + "-libreria"
    hub_path = "/srv/" + name
    password = secrets.token_hex(24)
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        port = listener.getsockname()[1]
    origin = "http://127.0.0.1:" + str(port)
    client = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))
    csrf = ""

    def request(path, method="GET", body=None, key=None):
        headers = {"Origin": origin, "X-CSRF-Token": csrf, "Content-Type": "application/json"}
        if key:
            headers["Idempotency-Key"] = key
        data = None if body is None else json.dumps(body).encode()
        message = urllib.request.Request(origin + "/api/administration/v1" + path, data=data, method=method, headers=headers)
        with client.open(message, timeout=30) as response:
            return json.loads(response.read()) if response.status != 204 else None

    def deployment(environment):
        return request("/apps/libreria-punto-aparte/environments/" + environment)

    def operation(environment, action, key=None):
        key = key or str(uuid.uuid4())
        path = "/apps/libreria-punto-aparte/environments/" + environment + "/operations"
        accepted = request(path, "POST", {"action": action}, key)
        deadline = time.monotonic() + 260
        while time.monotonic() < deadline:
            result = request(path + "/" + accepted["id"])
            if result["status"] == "failed":
                raise AssertionError(result)
            if result["status"] == "succeeded":
                print(environment.upper(), action, "OK", flush=True)
                return result
            time.sleep(1)
        raise TimeoutError("Operation did not finish")

    with tempfile.TemporaryDirectory(prefix=name) as temporary:
        temporary = Path(temporary)
        password_file = temporary / "admin_password"
        password_file.write_text(password, encoding="utf-8")
        catalog = temporary / "catalog"
        managed = catalog / "apps/libreria-punto-aparte"
        managed.mkdir(parents=True)
        fixture = {
            "services": {
                "mysql": {
                    "image": "mysql:8.4",
                    "environment": {"MYSQL_ROOT_PASSWORD": password},
                    "volumes": ["mysql-data:/var/lib/mysql"],
                    "healthcheck": {
                        "test": ["CMD-SHELL", "MYSQL_PWD=\"$$MYSQL_ROOT_PASSWORD\" mysql -h 127.0.0.1 -u root -e 'SELECT 1'"],
                        "interval": "2s", "timeout": "5s", "retries": 60,
                    },
                },
                "app": {
                    "image": "nginx:stable-alpine",
                    "depends_on": {"mysql": {"condition": "service_healthy"}},
                    "healthcheck": {
                        "test": ["CMD", "wget", "-q", "-O", "/dev/null", "http://127.0.0.1"],
                        "interval": "2s", "timeout": "3s", "retries": 10,
                    },
                },
            },
            "volumes": {"mysql-data": {}},
        }
        (managed / "compose.yaml").write_text(json.dumps(fixture), encoding="utf-8")
        (managed / "compose.pre.yaml").write_text("services: {}\n", encoding="utf-8")
        for environment in ("pre", "pro"):
            (managed / (".env." + environment)).write_text("", encoding="utf-8")
        configuration_file = temporary / "compose.json"
        environment = {
            **os.environ,
            "APPHUB_HOST_PATH": hub_path,
            "ADMIN_ORIGIN": origin,
            "ADMIN_PASSWORD_FILE": password_file.as_posix(),
            "ADMIN_LIBRERIA_PROJECT_PREFIX": managed_prefix,
        }
        configuration = json.loads(docker("compose", "--project-name", name, "-f", str(directory / "compose.yaml"), "config", "--format", "json", env=environment))
        mic = configuration["services"]["mic"]
        mic["environment"]["ADMIN_COOKIE_SECURE"] = "false"
        # A named volume makes this fixture usable on both Linux and Docker Desktop.
        mic["volumes"] = [item for item in mic["volumes"] if item["target"] != hub_path]
        mic["volumes"].append({"type": "volume", "source": "fixture", "target": hub_path, "read_only": True})
        configuration["volumes"]["fixture"] = {"external": True, "name": catalog_volume}
        configuration["services"]["spa"]["ports"] = [{"target": 8080, "published": str(port), "host_ip": "127.0.0.1", "protocol": "tcp"}]
        configuration_file.write_text(json.dumps(configuration), encoding="utf-8")

        def compose(*args):
            return docker("compose", "--project-name", name, "-f", str(configuration_file), *args)

        def managed_compose(target, *args):
            return compose("exec", "-T", "mic", "docker", "compose", "--project-name", managed_prefix + "-" + target,
                           "--env-file", hub_path + "/apps/libreria-punto-aparte/.env." + target,
                           "-f", hub_path + "/apps/libreria-punto-aparte/compose.yaml", *args)

        try:
            docker("volume", "create", catalog_volume)
            docker("create", "--name", helper, "--mount", "type=volume,source=" + catalog_volume + ",target=/catalog",
                   "--entrypoint", "true", configuration["services"]["mic"]["image"])
            docker("cp", str(catalog) + "/.", helper + ":/catalog")
            docker("rm", helper)
            compose("up", "-d", "--no-build", "--wait", "--wait-timeout", "120")
            csrf = request("/session", "POST", {"password": password})["csrfToken"]
            with urllib.request.urlopen(origin, timeout=10) as response:
                assert b'<div id="root"></div>' in response.read()
            assert deployment("pre")["state"] == "stopped"
            assert deployment("pro")["state"] == "stopped"
            key = str(uuid.uuid4())
            first = operation("pre", "start", key)
            mysql = managed_compose("pre", "ps", "--quiet", "mysql")
            docker("exec", "-e", "MYSQL_PWD=" + password, mysql, "mysql", "-uroot", "-e",
                   "CREATE DATABASE persistence_check; CREATE TABLE persistence_check.sentinel (id INT); INSERT INTO persistence_check.sentinel VALUES (42);")
            operation("pro", "start")
            operation("pre", "stop")
            states = {service["name"]: service["state"] for service in deployment("pre")["services"]}
            assert states == {"app": "stopped", "mysql": "running"}, states
            assert deployment("pro")["state"] == "running"
            operation("pre", "start")
            operation("pre", "restart")
            operation("pre", "shutdown")
            assert deployment("pre")["state"] == "stopped"
            assert deployment("pro")["state"] == "running"
            operation("pre", "start")
            assert docker("exec", "-e", "MYSQL_PWD=" + password, mysql, "mysql", "-uroot", "-N", "-e", "SELECT id FROM persistence_check.sentinel") == "42"
            compose("restart", "mic")
            compose("up", "-d", "--no-build", "--wait", "--wait-timeout", "120")
            csrf = request("/session", "POST", {"password": password})["csrfToken"]
            replay = operation("pre", "start", key)
            assert replay["id"] == first["id"]
            request("/session", "DELETE")
            print("Docker smoke OK. PRE/PRO isolation, MySQL persistence, secrets, proxy and operation recovery verified.", flush=True)
        finally:
            # Only projects created with this run's unique prefix are removed.
            for target in ("pre", "pro"):
                try:
                    docker("compose", "--project-name", managed_prefix + "-" + target,
                           "-f", str(managed / "compose.yaml"), "down", "--volumes")
                except subprocess.CalledProcessError:
                    pass
            try:
                compose("down", "--volumes", "--remove-orphans")
            finally:
                subprocess.run(["docker", "rm", "-f", helper], capture_output=True, timeout=30)
                docker("volume", "rm", catalog_volume)


if __name__ == "__main__":
    run()
