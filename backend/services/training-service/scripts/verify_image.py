"""Disposable Docker/PostgreSQL smoke test. Requires a previously built training image.
No project .env or real database is read. All resources created here are removed.
"""
import argparse
import json
import subprocess
import threading
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

OWNER_A = "550e8400-e29b-41d4-a716-446655440000"
OWNER_B = "550e8400-e29b-41d4-a716-446655440001"


def docker(*args):
    return subprocess.check_output(["docker", *args], text=True, encoding="utf-8", timeout=120).strip()


def request(base, method, path, token=None, body=None, internal=False):
    headers = {"Content-Type": "application/json", "X-User-Id": OWNER_B}
    if token:
        headers["X-Service-Token" if internal else "Authorization"] = token if internal else "Bearer " + token
    data = None if body is None else json.dumps(body).encode()
    try:
        with urlopen(Request(base + path, data=data, headers=headers, method=method), timeout=5) as response:
            return response.status, json.load(response), response.headers
    except HTTPError as error:
        return error.code, json.load(error), error.headers


class AuthStub(BaseHTTPRequestHandler):
    def do_GET(self):
        token = self.headers.get("Authorization")
        valid = token in ("Bearer " + "a" * 43, "Bearer " + "b" * 43)
        data = json.dumps({"userId": OWNER_B if token == "Bearer " + "b" * 43 else OWNER_A, "username": "smoke-test"}).encode()
        self.send_response(200 if valid else 401)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *_args):
        pass


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--image", default="level-profile18-training:test")
    args = parser.parse_args()
    suffix = uuid.uuid4().hex[:8]
    network, pg, app = ("level-profile18-" + suffix + part for part in ("-net", "-pg", "-app"))
    auth = ThreadingHTTPServer(("0.0.0.0", 0), AuthStub)
    threading.Thread(target=auth.serve_forever, daemon=True).start()
    try:
        docker("network", "create", "--label", "level.test=profile18", network)
        docker("run", "-d", "--name", pg, "--label", "level.test=profile18", "--network", network,
               "-e", "POSTGRES_USER=profiletest", "-e", "POSTGRES_PASSWORD=profile-test-only",
               "-e", "POSTGRES_DB=profiletest", "postgres:16")
        for _ in range(40):
            ready = subprocess.run(["docker", "exec", pg, "pg_isready", "-h", "127.0.0.1", "-U", "profiletest"], capture_output=True)
            if ready.returncode == 0:
                break
            time.sleep(0.5)
        else:
            raise AssertionError("Test PostgreSQL did not start")
        docker("run", "-d", "--name", app, "--label", "level.test=profile18", "--network", network,
               "-p", "127.0.0.1::8082", "--add-host", "host.docker.internal:host-gateway",
               "-e", "TRAINING_DB_URL=jdbc:postgresql://" + pg + ":5432/profiletest",
               "-e", "TRAINING_DB_USER=profiletest", "-e", "TRAINING_DB_PASSWORD=profile-test-only",
               "-e", "TRAINING_PROFILE_RUN_MIGRATIONS=true", "-e", "TRAINING_PROFILE_CONTEXT_TOKEN=smoke-secret",
               "-e", "SPRING_FLYWAY_ENABLED=true",
               "-e", "AUTH_URL=http://host.docker.internal:" + str(auth.server_port), args.image)
        port = docker("port", app, "8082/tcp").rsplit(":", 1)[1]
        base = "http://127.0.0.1:" + port

        def ready():
            deadline = time.monotonic() + 40
            while time.monotonic() < deadline:
                try:
                    if request(base, "GET", "/health")[0] == 200:
                        return
                except (URLError, OSError):
                    pass
                time.sleep(0.5)
            raise AssertionError("Training image did not become healthy")

        ready()
        print("PASS: image startup and PostgreSQL migration", flush=True)
        path = "/api/athlete/profile"
        assert request(base, "GET", path)[0] == 401
        draft = {"version": 0, "goal": "STRENGTH", "experience": "BEGINNER", "sharedFields": ["goal"]}
        status, saved, headers = request(base, "PUT", path, "a" * 43, draft)
        assert status == 200 and saved["version"] == 1 and saved["ownerId"] == OWNER_A
        assert "no-store" in headers["Cache-Control"]
        assert request(base, "GET", path, "b" * 43)[1]["goal"] is None
        assert request(base, "PUT", path, "a" * 43, draft)[0] == 409
        context_path = "/internal/training/profile-context/" + OWNER_A
        assert request(base, "GET", context_path, "smoke-secret", internal=True)[1] == {"context": {"goal": "STRENGTH"}, "revision": 1}
        assert request(base, "GET", context_path, "wrong", internal=True)[0] == 401
        docker("restart", app)
        # Docker can reassign an automatically published host port on restart.
        port = docker("port", app, "8082/tcp").rsplit(":", 1)[1]
        base = "http://127.0.0.1:" + port
        ready()
        assert request(base, "GET", path, "a" * 43)[1]["goal"] == "STRENGTH"
        draft.update(version=1, sharedFields=[])
        assert request(base, "PUT", path, "a" * 43, draft)[0] == 200
        assert request(base, "GET", context_path, "smoke-secret", internal=True)[1] == {"context": {}, "revision": 2}
        assert request(base, "GET", path, "r" * 43)[0] == 401
        print("PASS: Docker health, PostgreSQL migration, owner isolation, validation, consent, restart persistence and revocation", flush=True)
    except Exception:
        subprocess.run(["docker", "logs", "--tail", "60", app], check=False)
        raise
    finally:
        auth.shutdown()
        auth.server_close()
        for name in (app, pg):
            subprocess.run(["docker", "rm", "-f", name], capture_output=True, check=False)
        subprocess.run(["docker", "network", "rm", network], capture_output=True, check=False)


if __name__ == "__main__":
    main()
