"""T18 end-to-end test: real Gateway/Auth/Training/AI, disposable PostgreSQL, simulated model.
Run with AI requirements installed and the three Java services packaged. Reads no .env.
"""
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen
import uuid
import psycopg

ROOT = Path(__file__).resolve().parents[3]
CAPTURED = []


def docker(*args):
    return subprocess.check_output(["docker", *args], text=True, timeout=90).strip()


def port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def api(base, method, path, expected=200, body=None, token=None):
    headers = {"Content-Type": "application/json", "X-User-Id": str(uuid.uuid4())}
    if token:
        headers["Authorization"] = "Bearer " + token
    request = Request(base + path, headers=headers, method=method,
                      data=None if body is None else json.dumps(body).encode())
    try:
        response = urlopen(request, timeout=8)
    except HTTPError as error:
        response = error
    with response:
        data = response.read()
        assert response.status == expected, f"{method} {path}: {response.status} {data!r}"
        return json.loads(data) if data else None


class Model(BaseHTTPRequestHandler):
    def send(self, status, body):
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        self.send(200, {"models": [{"name": "test-profile-model"}]}) if self.path == "/api/tags" else self.send(503, {})

    def do_POST(self):
        payload = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        CAPTURED.append(payload)
        answer = "Objetivo STRENGTH" if "STRENGTH" in json.dumps(payload) else "Orientación general"
        self.send(200, {"done": True, "message": {"content": answer}})

    def log_message(self, *_args):
        pass


def main():
    java = str(Path(os.environ["JAVA_HOME"]) / "bin/java.exe") if os.name == "nt" else shutil.which("java")
    jars = {"auth": ROOT / "backend/services/auth-service/target/auth-service.jar",
            "training": ROOT / "backend/services/training-service/target/training-service.jar",
            "gateway": ROOT / "backend/api-gateway/target/api-gateway.jar"}
    for jar in jars.values():
        assert jar.exists(), f"Package first: {jar}"
    name = "level-profile18-e2e-" + uuid.uuid4().hex[:8]
    logs = Path(tempfile.mkdtemp(prefix="level-profile18-e2e-"))
    processes, handles = {}, []
    model = ThreadingHTTPServer(("127.0.0.1", 0), Model)
    threading.Thread(target=model.serve_forever, daemon=True).start()
    endpoints = {key: "http://127.0.0.1:" + str(port()) for key in ("auth", "training", "ai", "gateway")}

    def start(key, command, env, cwd=ROOT):
        handle = (logs / (key + ".log")).open("ab")
        handles.append(handle)
        processes[key] = subprocess.Popen(command, cwd=cwd, env={**os.environ, **env}, stdout=handle,
                                          stderr=subprocess.STDOUT,
                                          creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0)
        deadline = time.monotonic() + 50
        while time.monotonic() < deadline:
            if processes[key].poll() is not None:
                raise AssertionError(f"{key} exited; logs: {logs}")
            try:
                api(endpoints[key], "GET", "/health")
                return
            except (URLError, OSError, AssertionError):
                time.sleep(.3)
        raise AssertionError(f"{key} unhealthy; logs: {logs}")

    try:
        docker("run", "-d", "--name", name, "--label", "level.test=profile18-unified",
               "-e", "POSTGRES_USER=profiletest", "-e", "POSTGRES_PASSWORD=profile-test-only",
               "-p", "127.0.0.1::5432", "postgres:16")
        pgport = docker("port", name, "5432/tcp").rsplit(":", 1)[1]
        for _ in range(50):
            if subprocess.run(["docker", "exec", name, "pg_isready", "-h", "127.0.0.1", "-U", "profiletest"], capture_output=True).returncode == 0:
                break
            time.sleep(.3)
        connection = f"postgresql://profiletest:profile-test-only@127.0.0.1:{pgport}/"
        with psycopg.connect(connection + "postgres", autocommit=True) as db:
            for database in ("auth_test", "training_test", "ai_test"):
                db.execute("CREATE DATABASE " + database)
        with psycopg.connect(connection + "ai_test") as db:
            for migration in sorted((ROOT / "backend/services/ai-service/migrations").glob("V*.sql")):
                db.execute(migration.read_text(encoding="utf-8"))
        base_env = {"AUTH_URL": endpoints["auth"], "TRAINING_URL": endpoints["training"],
                    "AI_URL": endpoints["ai"], "TRAINING_PROFILE_CONTEXT_TOKEN": "dedicated-profile-test-only"}
        start("auth", [java, "-jar", str(jars["auth"]), "--auth.outbox.enabled=false"], {
            **base_env, "AUTH_PORT": endpoints["auth"].rsplit(":", 1)[1],
            "AUTH_DB_URL": f"jdbc:postgresql://127.0.0.1:{pgport}/auth_test",
            "AUTH_DB_USER": "profiletest", "AUTH_DB_PASSWORD": "profile-test-only", "AUTH_RUN_MIGRATIONS": "true"})
        start("training", [java, "-jar", str(jars["training"]), "--spring.flyway.enabled=true"], {
            **base_env, "SERVER_PORT": endpoints["training"].rsplit(":", 1)[1],
            "TRAINING_DB_URL": f"jdbc:postgresql://127.0.0.1:{pgport}/training_test",
            "TRAINING_DB_USER": "profiletest", "TRAINING_DB_PASSWORD": "profile-test-only",
            "TRAINING_PROFILE_RUN_MIGRATIONS": "true"})
        ai_command = [sys.executable, "-m", "uvicorn", "ai_service.main:app", "--host", "127.0.0.1",
                      "--port", endpoints["ai"].rsplit(":", 1)[1], "--loop", "ai_service.runtime:database_loop"]
        ai_env = {**base_env, "AI_DATABASE_URL": connection + "ai_test", "OLLAMA_MODEL": "test-profile-model",
                  "OLLAMA_BASE_URL": f"http://127.0.0.1:{model.server_port}",
                  "PROGRESS_URL": f"http://127.0.0.1:{model.server_port}"}
        start("ai", ai_command, ai_env, ROOT / "backend/services/ai-service")
        start("gateway", [java, "-jar", str(jars["gateway"])], {
            **base_env, "GATEWAY_PORT": endpoints["gateway"].rsplit(":", 1)[1], "ROUTING_MODE": "services"})
        origin = endpoints["gateway"]
        accounts = []
        for suffix in ("a", "b"):
            accounts.append(api(origin, "POST", "/api/auth/register", 201,
                                {"username": "profile_" + suffix + uuid.uuid4().hex[:8], "password": "profile-test-password"}))
        token = accounts[0]["token"]
        other = accounts[1]["token"]
        profile_path = "/api/athlete/profile"
        draft = {"version": 0, "goal": "STRENGTH", "experience": "BEGINNER", "equipment": ["DUMBBELLS"], "sharedFields": ["goal"]}
        api(origin, "PUT", profile_path, body=draft, token=token)
        assert api(origin, "GET", profile_path, token=other)["goal"] is None
        api(origin, "PUT", profile_path, 409, draft, token)
        chat = {"messages": [{"role": "user", "content": "Dame una orientación"}]}
        answer = api(origin, "POST", "/api/ai/chat", body=chat, token=token)
        assert "STRENGTH" in answer["answer"]
        assert "BEGINNER" not in json.dumps(CAPTURED[-1]) and "DUMBBELLS" not in json.dumps(CAPTURED[-1])
        assert str(accounts[0]["id"]) not in json.dumps(CAPTURED[-1])
        api(origin, "POST", "/api/ai/chat", body=chat, token=other)
        assert "STRENGTH" not in json.dumps(CAPTURED[-1])
        quest = api(origin, "POST", "/api/quests", 201, {"title": "Test", "exercises": [{"name": "Press", "sets": 2, "reps": 8, "weightKg": 0}]}, token)
        recommendation = {"questId": quest["questId"]}
        suggestion = api(origin, "POST", "/api/progression/recommendation", body=recommendation, token=token)
        assert "STRENGTH" in json.dumps(CAPTURED[-1])
        draft.update(version=1, sharedFields=[])
        api(origin, "PUT", profile_path, body=draft, token=token)
        processes["ai"].terminate(); processes["ai"].wait(timeout=15)
        start("ai", ai_command, ai_env, ROOT / "backend/services/ai-service")
        follow = {"conversationId": answer["conversationId"], "messages": [{"role": "user", "content": "Otra pregunta"}]}
        api(origin, "POST", "/api/ai/chat", body=follow, token=token)
        assert "STRENGTH" not in json.dumps(CAPTURED[-1])
        assert "Dame una orientación" not in json.dumps(CAPTURED[-1], ensure_ascii=False)
        new_suggestion = api(origin, "POST", "/api/progression/recommendation", body=recommendation, token=token)
        assert new_suggestion["id"] != suggestion["id"]
        assert "STRENGTH" not in json.dumps(CAPTURED[-1])
        api(origin, "POST", "/api/auth/logout", 204, token=token)
        api(origin, "GET", profile_path, 401, token=token)
        print("PASS: real Gateway + T13 + T03 + T04, two accounts, authorized model payload, recommendations, AI restart, consent revocation and logout", flush=True)
    except Exception:
        for key in processes:
            print(f"--- {key}: {logs / (key + '.log')} ---", flush=True)
            print((logs / (key + ".log")).read_text(encoding="utf-8", errors="replace")[-4000:], flush=True)
        raise
    finally:
        for process in reversed(list(processes.values())):
            if process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=15)
                except subprocess.TimeoutExpired:
                    process.kill(); process.wait()
        for handle in handles:
            handle.close()
        model.shutdown(); model.server_close()
        subprocess.run(["docker", "rm", "-f", name], capture_output=True, check=False)
        print(f"Test logs: {logs}", flush=True)


if __name__ == "__main__":
    main()
