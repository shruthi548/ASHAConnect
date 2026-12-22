from dataclasses import replace
from typing import Any

import pytest
from fastapi.testclient import TestClient

from backend.database import get_database
from backend.main import app
from backend.security import settings
from backend.security import hash_password


class _FakeCursor(list):
    pass


class _FakeCollection:
    """Minimal in-memory collection substitute strictly for pytest unit tests."""

    def __init__(self, docs: list[dict[str, Any]] | None = None):
        self.docs: list[dict[str, Any]] = list(docs or [])

    def _matches(self, doc: dict[str, Any], query: dict[str, Any]) -> bool:
        for key, value in query.items():
            if key == "$or":
                if not any(self._matches(doc, sub) for sub in value):
                    return False
            elif isinstance(value, dict) and "$gt" in value:
                doc_val = doc.get(key)
                if doc_val is None or str(doc_val) <= str(value["$gt"]):
                    return False
            else:
                if doc.get(key) != value:
                    return False
        return True

    def find_one(self, query: dict[str, Any]) -> dict[str, Any] | None:
        for doc in self.docs:
            if self._matches(doc, query):
                return dict(doc)
        return None

    def find(self, query: dict[str, Any] | None = None) -> _FakeCursor:
        if not query:
            return _FakeCursor(dict(d) for d in self.docs)
        return _FakeCursor(dict(d) for d in self.docs if self._matches(d, query))

    def update_one(
        self,
        filter_query: dict[str, Any],
        update: dict[str, Any],
        upsert: bool = False,
    ) -> None:
        fields = update.get("$set", {})
        for idx, doc in enumerate(self.docs):
            if self._matches(doc, filter_query):
                updated = dict(doc)
                updated.update(fields)
                self.docs[idx] = updated
                return
        if upsert:
            created = dict(filter_query)
            created.update(fields)
            self.docs.append(created)


class _FakeDatabase:
    def __init__(self):
        self.collections: dict[str, _FakeCollection] = {
            "users": _FakeCollection(
                [
                    {
                        "id": "user-1",
                        "full_name": "Lakshmi ASHA",
                        "phone_number": "9876543210",
                        "role": "asha_worker",
                        "asha_id": "ASHA-001",
                        "password_hash": hash_password("Secret@123"),
                        "deleted_at": None,
                    }
                ]
            ),
            "asha_workers": _FakeCollection(
                [
                    {
                        "user_id": "user-1",
                        "asha_id": "ASHA-001",
                        "ward": "4",
                        "local_body": "Sample Panchayat",
                    }
                ]
            ),
            "households": _FakeCollection(),
            "beneficiaries": _FakeCollection(),
            "health_records": _FakeCollection(),
            "visit_logs": _FakeCollection(),
            "medicine_records": _FakeCollection(),
        }

    def __getitem__(self, name: str) -> _FakeCollection:
        return self.collections[name]


@pytest.fixture
def client_and_db(monkeypatch):
    # Settings is intentionally frozen; replace the module reference for this
    # test instead of mutating its fields. This remains isolated by monkeypatch.
    monkeypatch.setattr(
        "backend.security.settings",
        replace(
            settings,
            jwt_secret_key="test-secret-key-only-for-unit-tests-32bytes",
        ),
    )
    fake_db = _FakeDatabase()
    app.dependency_overrides[get_database] = lambda: fake_db
    yield TestClient(app), fake_db
    app.dependency_overrides.clear()


def _auth_headers(client: TestClient) -> dict[str, str]:
    resp = client.post(
        "/auth/login",
        json={"identifier": "9876543210", "password": "Secret@123"},
    )
    assert resp.status_code == 200
    token = resp.json()["access_token"]
    return {"Authorization": f"Bearer {token}"}


def test_login_succeeds_and_enriches_worker_profile(client_and_db):
    client, _ = client_and_db
    resp = client.post(
        "/auth/login",
        json={"identifier": "9876543210", "password": "Secret@123"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["token_type"] == "bearer"
    assert data["user"]["full_name"] == "Lakshmi ASHA"
    assert data["user"]["ward"] == "4"
    assert data["user"]["local_body"] == "Sample Panchayat"


def test_login_rejects_wrong_password(client_and_db):
    client, _ = client_and_db
    resp = client.post(
        "/auth/login",
        json={"identifier": "9876543210", "password": "wrong-password"},
    )
    assert resp.status_code == 401


def test_sync_push_requires_auth(client_and_db):
    client, _ = client_and_db
    resp = client.post("/sync/push", json={"items": []})
    assert resp.status_code == 401


def test_sync_push_is_idempotent_and_handles_soft_delete(client_and_db):
    client, fake_db = client_and_db
    headers = _auth_headers(client)

    payload = {
        "items": [
            {
                "queue_id": "q-1",
                "entity_type": "households",
                "entity_id": "hh-uuid-1",
                "operation": "create",
                "payload": {
                    "id": "hh-uuid-1",
                    "head_name": "Radha",
                    "ward": "4",
                    "updated_at": "2026-12-21T10:00:00+00:00",
                },
            }
        ]
    }
    # Push twice to simulate retry -> must not duplicate!
    r1 = client.post("/sync/push", json=payload, headers=headers)
    r2 = client.post("/sync/push", json=payload, headers=headers)
    assert r1.status_code == 200
    assert r2.status_code == 200
    assert r1.json()["results"][0]["status"] == "synced"
    assert len(fake_db["households"].docs) == 1

    # Older update must not overwrite newer data
    older = {
        "items": [
            {
                "queue_id": "q-old",
                "entity_type": "households",
                "entity_id": "hh-uuid-1",
                "operation": "update",
                "payload": {
                    "id": "hh-uuid-1",
                    "head_name": "STALE NAME",
                    "updated_at": "2026-12-20T10:00:00+00:00",
                },
            }
        ]
    }
    client.post("/sync/push", json=older, headers=headers)
    assert fake_db["households"].docs[0]["head_name"] == "Radha"

    # Soft delete sets deleted_at without removing document
    delete_req = {
        "items": [
            {
                "queue_id": "q-del",
                "entity_type": "households",
                "entity_id": "hh-uuid-1",
                "operation": "delete",
                "payload": {
                    "id": "hh-uuid-1",
                    "head_name": "Radha",
                    "updated_at": "2026-12-21T11:00:00+00:00",
                    "deleted_at": "2026-12-21T11:00:00+00:00",
                },
            }
        ]
    }
    r_del = client.post("/sync/push", json=delete_req, headers=headers)
    assert r_del.json()["results"][0]["status"] == "synced"
    assert fake_db["households"].docs[0]["deleted_at"] is not None


def test_sync_push_rejects_disallowed_collection(client_and_db):
    client, _ = client_and_db
    headers = _auth_headers(client)
    resp = client.post(
        "/sync/push",
        json={
            "items": [
                {
                    "queue_id": "q-bad",
                    "entity_type": "users",
                    "entity_id": "evil-1",
                    "operation": "update",
                    "payload": {"role": "admin"},
                }
            ]
        },
        headers=headers,
    )
    assert resp.status_code == 200
    assert resp.json()["results"][0]["status"] == "failed"


def test_sync_pull_returns_changes_since_timestamp(client_and_db):
    client, _ = client_and_db
    headers = _auth_headers(client)
    client.post(
        "/sync/push",
        json={
            "items": [
                {
                    "queue_id": "q-1",
                    "entity_type": "beneficiaries",
                    "entity_id": "ben-1",
                    "operation": "create",
                    "payload": {
                        "id": "ben-1",
                        "household_id": "hh-1",
                        "full_name": "Priya",
                        "updated_at": "2026-12-21T12:00:00+00:00",
                    },
                }
            ]
        },
        headers=headers,
    )

    resp = client.get(
        "/sync/pull",
        params={"since": "2026-12-21T11:00:00+00:00"},
        headers=headers,
    )
    assert resp.status_code == 200
    assert len(resp.json()["data"]["beneficiaries"]) == 1
    assert resp.json()["data"]["beneficiaries"][0]["full_name"] == "Priya"

    empty = client.get(
        "/sync/pull",
        params={"since": "2026-12-22T00:00:00+00:00"},
        headers=headers,
    )
    assert empty.status_code == 200
    assert empty.json()["data"]["beneficiaries"] == []
