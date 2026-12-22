"""Runs the real Flutter queue -> FastAPI -> Atlas sync test safely.

Secrets are loaded by backend.config and passed only in child-process memory.
The script prints boolean/count results, never environment values or tokens.
It removes only the five uniquely marked records created by this run.
"""

from __future__ import annotations

import json
import os
import shutil
import socket
import subprocess
import sys
import time
import uuid
from pathlib import Path
from urllib.error import URLError
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from backend.config import settings
from backend.database import SYNC_COLLECTIONS, ensure_sync_indexes, get_database, ping_database
from backend.security import create_access_token


MOBILE = ROOT / "asha_mobile"
RECORD_SUFFIXES = {
    "households": "household",
    "beneficiaries": "beneficiary",
    "health_records": "health",
    "visit_logs": "visit",
    "medicine_records": "medicine",
}


def _free_local_port() -> int:
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        return int(listener.getsockname()[1])


def _health_is_ready(url: str) -> bool:
    try:
        with urlopen(f"{url}/health", timeout=2) as response:
            payload = json.loads(response.read())
        return response.status == 200 and payload.get("mongodb_connected") is True
    except (OSError, ValueError, URLError):
        return False


def _post_sync(url: str, token: str, items: list[dict[str, object]]) -> list[str]:
    import httpx

    response = httpx.post(
        f"{url}/sync/push",
        json={"items": items},
        headers={"Authorization": f"Bearer {token}"},
        timeout=20,
    )
    response.raise_for_status()
    return [str(result.get("status", "")) for result in response.json()["results"]]


def _cleanup_filters(marker: str) -> dict[str, dict[str, object]]:
    return {
        "households": {"asha_worker_id": marker},
        "beneficiaries": {"mobile_number": marker},
        "health_records": {"details.test_marker": marker},
        "visit_logs": {"observations": f"Temporary Atlas sync test {marker}"},
        "medicine_records": {"remarks": f"Temporary Atlas sync test {marker}"},
    }


def main() -> int:
    db = get_database()
    if not ping_database():
        print("atlas_ping_passed=False")
        return 1
    print("atlas_ping_passed=True")

    ensure_sync_indexes(db)
    index_ok = all(
        any(
            dict(index["key"]) == {"id": 1} and index.get("unique", False)
            for index in db[name].list_indexes()
        )
        for name in SYNC_COLLECTIONS
    )
    if not index_ok:
        print("unique_id_indexes_verified=False")
        return 1
    print("unique_id_indexes_verified=True")

    marker = uuid.uuid4().hex
    record_ids = {name: f"sync-e2e-{marker}-{suffix}" for name, suffix in RECORD_SUFFIXES.items()}
    if any(db[name].find_one({"id": record_id}) for name, record_id in record_ids.items()):
        print("test_record_id_collision=True")
        return 1

    port = _free_local_port()
    base_url = f"http://127.0.0.1:{port}"
    token = create_access_token(f"sync-e2e-{marker}")
    child_env = os.environ.copy()
    # The server loads these from backend/.env itself. Do not pass them to Flutter.
    child_env.pop("MONGODB_URI", None)
    child_env.pop("JWT_SECRET_KEY", None)
    child_env["ASHA_SYNC_E2E_TOKEN"] = token
    child_env["ASHA_SYNC_E2E_BASE_URL"] = base_url
    child_env["ASHA_SYNC_E2E_MARKER"] = marker

    server = subprocess.Popen(
        [
            sys.executable,
            "-m",
            "uvicorn",
            "backend.main:app",
            "--host",
            "127.0.0.1",
            "--port",
            str(port),
            "--log-level",
            "warning",
        ],
        cwd=ROOT,
        env=child_env,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )

    succeeded = False
    try:
        deadline = time.monotonic() + 30
        while time.monotonic() < deadline and server.poll() is None:
            if _health_is_ready(base_url):
                break
            time.sleep(0.25)
        else:
            print("local_fastapi_health_ready=False")
            return 1

        print("local_fastapi_health_ready=True")
        flutter = shutil.which("flutter")
        if not flutter:
            print("flutter_command_found=False")
            return 1
        command = f'"{flutter}" test test/sync_service_e2e_test.dart --reporter expanded'
        completed = subprocess.run(
            command,
            cwd=MOBILE,
            env=child_env,
            shell=True,
            timeout=300,
            check=False,
        )
        if completed.returncode != 0:
            print("flutter_client_e2e_passed=False")
            return 1
        print("flutter_client_e2e_passed=True")

        documents: dict[str, dict[str, object]] = {}
        for name, record_id in record_ids.items():
            document = db[name].find_one({"id": record_id})
            if document is None:
                print("atlas_test_records_verified=0")
                return 1
            documents[name] = document
        print("atlas_test_records_verified=5")

        retry_items: list[dict[str, object]] = []
        for index, (name, record_id) in enumerate(record_ids.items()):
            payload = {
                key: value
                for key, value in documents[name].items()
                if key not in {"_id", "synced_at", "synced_by_user_id"}
            }
            retry_items.append(
                {
                    "queue_id": f"retry-{marker}-{index}",
                    "entity_type": name,
                    "entity_id": record_id,
                    "operation": "create",
                    "payload": payload,
                }
            )

        first_retry = _post_sync(base_url, token, retry_items)
        second_retry = _post_sync(base_url, token, retry_items)
        retry_ok = (
            len(first_retry) == 5
            and len(second_retry) == 5
            and all(status == "synced" for status in first_retry + second_retry)
        )
        unique_ok = all(
            len(list(db[name].find({"id": record_id}, {"_id": 1}).limit(2))) == 1
            for name, record_id in record_ids.items()
        )
        print("duplicate_retry_confirmations_passed=" + str(retry_ok))
        print("one_document_per_test_id_verified=" + str(unique_ok))
        succeeded = retry_ok and unique_ok
        return 0 if succeeded else 1
    except subprocess.TimeoutExpired:
        print("flutter_client_e2e_timed_out=True")
        return 1
    except Exception as exc:
        print("live_sync_e2e_failed=True")
        print("exception_type=" + type(exc).__name__)
        return 1
    finally:
        # Delete only records carrying this run's random marker and expected IDs.
        cleanup_filters = _cleanup_filters(marker)
        cleaned = 0
        for name, record_id in record_ids.items():
            query = {"id": record_id, **cleanup_filters[name]}
            try:
                result = db[name].delete_one(query)
                cleaned += result.deleted_count
            except Exception:
                pass
        print("temporary_test_records_cleaned=" + str(cleaned))
        if server.poll() is None:
            server.terminate()
            try:
                server.wait(timeout=5)
            except subprocess.TimeoutExpired:
                server.kill()
                server.wait(timeout=5)


if __name__ == "__main__":
    raise SystemExit(main())
