"""Start only disposable, loopback-bound dependencies for HTTP integration tests."""

import json
import os
import socket
import subprocess
import sys
import tempfile
import threading
import time
import uuid
from contextlib import ExitStack, contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import ProxyHandler, Request, build_opener

import psycopg
from psycopg import sql

ROOT = Path(__file__).resolve().parents[3]
SIMULATED_MODEL = "levelandlift-test-model"
REAL_MODEL = "qwen3:4b-instruct-2507-q4_K_M"
HTTP = build_opener(ProxyHandler({}))


def docker(*args):
    return subprocess.check_output(["docker", *args], text=True, timeout=90).strip()


def loopback_urls(*names):
    with ExitStack() as resources:
        result = {}
        for name in names:
            sock = resources.enter_context(socket.socket())
            sock.bind(("127.0.0.1", 0))
            result[name] = f"http://127.0.0.1:{sock.getsockname()[1]}"
        return result


def api(base, method, path, expected=200, body=None, token=None, timeout=8):
    headers = {"Content-Type": "application/json", "X-User-Id": str(uuid.uuid4())}
    if token:
        headers["Authorization"] = "Bearer " + token
    request = Request(base + path, headers=headers, method=method,
                      data=None if body is None else json.dumps(body).encode())
    try:
        response = HTTP.open(request, timeout=timeout)
    except HTTPError as error:
        response = error
    with response:
        data = response.read()
        assert response.status == expected, (
            f"{method} {path}: {response.status}, esperado {expected}. {data[:300].decode(errors='replace')}"
        )
        return json.loads(data) if data else None


class Dependencies(ThreadingHTTPServer):
    def __init__(self, service_token):
        super().__init__(("127.0.0.1", 0), DependencyHandler)
        self.service_token = service_token
        self.mode = "valid"
        self.requests = []
        self.reservations = []


class DependencyHandler(BaseHTTPRequestHandler):
    def respond(self, status, body=None):
        data = json.dumps(body).encode() if body is not None else b""
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        if data:
            self.wfile.write(data)

    def read_json(self):
        if self.headers.get("Transfer-Encoding", "").lower() != "chunked":
            return json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        data = bytearray()
        while count := int(self.rfile.readline().partition(b";")[0], 16):
            data.extend(self.rfile.read(count))
            self.rfile.read(2)
        return json.loads(data)

    def do_GET(self):
        if self.path == "/api/tags":
            self.respond(200, {"models": [{"name": SIMULATED_MODEL}]})
        elif self.path.startswith("/internal/progress/metrics/") and self.authorized():
            self.respond(200, {"userId": self.path.rsplit("/", 1)[1], "compliance": {}, "stagnatedExercises": []})
        else:
            self.respond(404)

    def do_POST(self):
        if self.path != "/api/chat":
            self.respond(404)
            return
        payload = self.read_json()
        self.server.requests.append(payload)
        if self.server.mode == "unavailable":
            self.respond(503)
            return
        if self.server.mode == "invalid":
            self.respond(200, {"done": True, "message": {"content": '{"title":"Sin ejercicios"}'}}
                         if "format" in payload else {"done": False, "message": {"content": "Incompleto"}})
            return
        if "format" in payload:
            answer = json.dumps({"title": "Rutina de prueba", "exercises": [{"exercise": 1, "sets": 3, "reps": 8}]})
        else:
            answer = "Objetivo STRENGTH" if "STRENGTH" in json.dumps(payload) else "Orientación general"
        self.respond(200, {"done": True, "message": {"content": answer}})

    def authorized(self):
        return self.headers.get("X-Service-Token") == self.server.service_token

    def do_PUT(self):
        if not self.path.startswith("/internal/gamification/reservations/") or not self.authorized():
            self.respond(404)
            return
        self.server.reservations.append((self.path.rsplit("/", 1)[1], self.read_json()["userId"]))
        self.respond(200, {})

    def do_DELETE(self):
        self.respond(204 if self.authorized() else 404)

    def log_message(self, *_args):
        pass


class IsolatedStack:
    def __init__(self, logs, model, instance):
        self.logs = logs
        self.model = model
        self.instance = instance
        self.endpoints = loopback_urls("auth", "training", "ai", "gateway")
        self.origin = self.endpoints["gateway"]
        self.processes = {}
        self.password = uuid.uuid4().hex
        self.container = None
        self.jars = {
            "auth": ROOT / "backend/services/auth-service/target/auth-service.jar",
            "training": ROOT / "backend/services/training-service/target/training-service.jar",
            "gateway": ROOT / "backend/api-gateway/target/api-gateway.jar",
        }
        for jar in self.jars.values():
            if not jar.is_file():
                raise RuntimeError(f"Compila primero {jar.relative_to(ROOT)}")
        jdk = os.environ.get("JAVA_HOME")
        executable = "java.exe" if os.name == "nt" else "java"
        self.java = str(Path(jdk) / "bin" / executable) if jdk else executable
        self.stub_origin = f"http://127.0.0.1:{self.model.server_port}"
        self.service_env = {
            "AUTH_URL": self.endpoints["auth"], "TRAINING_URL": self.endpoints["training"],
            "AI_URL": self.endpoints["ai"], "GAMIFICATION_URL": self.stub_origin,
            "PROGRESS_URL": self.stub_origin, "NOTIFICATION_URL": self.stub_origin,
            "TRAINING_PROFILE_CONTEXT_TOKEN": uuid.uuid4().hex,
            "TRAINING_INTERNAL_TOKEN": self.model.service_token, "AI_INTERNAL_TOKEN": self.model.service_token,
            "APP_TIME_ZONE": "America/Guayaquil",
        }

    def register(self):
        return api(self.origin, "POST", "/api/auth/register", 201,
                   {"username": "athlete_" + uuid.uuid4().hex[:12], "password": uuid.uuid4().hex})

    def db_url(self, database):
        return f"postgresql://test_runner:{self.password}@127.0.0.1:{self.pgport}/{database}"

    def db(self, database, **options):
        return psycopg.connect(self.db_url(database), connect_timeout=3, **options)

    def start(self):
        self.container = docker(
            "run", "--rm", "-d", "--label", f"level.integration-test={self.instance}",
            "-e", "POSTGRES_USER=test_runner", "-e", f"POSTGRES_PASSWORD={self.password}",
            "-p", "127.0.0.1::5432", "postgres:15-alpine",
        )
        self.pgport = docker("port", self.container, "5432/tcp").rsplit(":", 1)[1]
        for _ in range(60):
            probe = subprocess.run(
                ["docker", "exec", self.container, "pg_isready", "-h", "127.0.0.1", "-U", "test_runner"],
                capture_output=True, timeout=5,
            )
            if probe.returncode == 0:
                break
            time.sleep(0.3)
        else:
            raise RuntimeError("El PostgreSQL desechable no quedó disponible")

        with self.db("postgres", autocommit=True) as db:
            for name in ("auth_test", "training_test", "ai_test"):
                db.execute(sql.SQL("CREATE DATABASE {}").format(sql.Identifier(name)))
        with self.db("ai_test") as db:
            for migration in sorted((ROOT / "backend/services/ai-service/migrations").glob("V*.sql")):
                db.execute(migration.read_text(encoding="utf-8"))

        self._start("auth", self._java_command("auth", "--auth.outbox.enabled=false"), {
            "AUTH_PORT": self._port("auth"), "AUTH_DB_URL": f"jdbc:postgresql://127.0.0.1:{self.pgport}/auth_test",
            "AUTH_DB_USER": "test_runner", "AUTH_DB_PASSWORD": self.password, "AUTH_RUN_MIGRATIONS": "true",
        })
        self._start("training", self._java_command("training", "--spring.flyway.enabled=true"), {
            "SERVER_PORT": self._port("training"),
            "TRAINING_DB_URL": f"jdbc:postgresql://127.0.0.1:{self.pgport}/training_test",
            "TRAINING_DB_USER": "test_runner", "TRAINING_DB_PASSWORD": self.password,
            "TRAINING_PROFILE_RUN_MIGRATIONS": "true", "TRAINING_OUTBOX_ENABLED": "false",
        })
        self.restart_ai()
        self._start("gateway", self._java_command("gateway"), {
            "GATEWAY_PORT": self._port("gateway"), "ROUTING_MODE": "services",
        })

    def _port(self, key):
        return self.endpoints[key].rsplit(":", 1)[1]

    def _java_command(self, key, *flags):
        return [self.java, "-jar", str(self.jars[key]), "--server.address=127.0.0.1", *flags]

    def restart_ai(self, *, real=False):
        self.stop("ai")
        command = [sys.executable, "-m", "uvicorn", "ai_service.main:app", "--host", "127.0.0.1",
                   "--port", self._port("ai"), "--loop", "ai_service.runtime:database_loop"]
        self._start("ai", command, {
            "AI_DATABASE_URL": self.db_url("ai_test"),
            "OLLAMA_BASE_URL": "http://127.0.0.1:11434" if real else self.stub_origin,
            "OLLAMA_MODEL": REAL_MODEL if real else SIMULATED_MODEL,
        }, cwd=ROOT / "backend/services/ai-service")

    def _start(self, key, command, env, *, cwd=None):
        inherited = {"PATH", "SYSTEMROOT", "WINDIR", "TEMP", "TMP", "HOME", "USERPROFILE",
                     "LANG", "LC_ALL", "COMSPEC"}
        process_env = {name: value for name, value in os.environ.items() if name.upper() in inherited}
        process_env.update(self.service_env, **env, PYTHONDONTWRITEBYTECODE="1")
        with (self.logs / f"{key}.log").open("ab") as output:
            self.processes[key] = subprocess.Popen(
                command, cwd=cwd or self.logs, env=process_env, stdout=output, stderr=subprocess.STDOUT,
                creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0,
            )
        until = time.monotonic() + 65
        while time.monotonic() < until:
            if self.processes[key].poll() is not None:
                break
            try:
                if api(self.endpoints[key], "GET", "/health", timeout=2)["status"] == "UP":
                    return
            except (AssertionError, URLError, OSError):
                time.sleep(0.3)
        raise RuntimeError(f"{key} no quedó disponible")

    def stop(self, key):
        process = self.processes.pop(key, None)
        if process is not None and process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=12)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait(timeout=5)

    def close(self):
        for name in reversed(tuple(self.processes)):
            self.stop(name)
        if self.container:
            docker("stop", self.container)


@contextmanager
def isolated_stack():
    with tempfile.TemporaryDirectory(prefix="levelandlift-integration-") as temporary:
        logs = Path(temporary)
        with Dependencies(uuid.uuid4().hex) as model:
            server = threading.Thread(target=model.serve_forever, daemon=True)
            server.start()
            stack = None
            try:
                stack = IsolatedStack(logs, model, uuid.uuid4().hex)
                stack.start()
                yield stack
            except Exception:
                for log in sorted(logs.glob("*.log")):
                    print(f"--- {log.name} ---\n{log.read_text(encoding='utf-8', errors='replace')[-3000:]}")
                raise
            finally:
                try:
                    if stack is not None:
                        stack.close()
                finally:
                    model.shutdown()
                    server.join(timeout=3)
