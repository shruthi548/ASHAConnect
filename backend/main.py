from contextlib import asynccontextmanager
from datetime import datetime, timezone
from typing import Any

from fastapi import Depends, FastAPI, HTTPException, Query, status
from fastapi.middleware.cors import CORSMiddleware
from pymongo.database import Database

from .config import settings
from .database import (
    SYNC_COLLECTIONS,
    close_client,
    ensure_sync_indexes,
    get_database,
    ping_database,
)
from .schemas import (
    LoginRequest,
    LoginResponse,
    SyncItemResult,
    SyncPullResponse,
    SyncPushRequest,
    SyncPushResponse,
    UserResponse,
)
from .security import create_access_token, get_current_user, verify_password


def _utc_now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _parse_iso(value: Any) -> datetime | None:
    if not isinstance(value, str) or not value.strip():
        return None
    normalized = value.strip().replace("Z", "+00:00")
    try:
        dt = datetime.fromisoformat(normalized)
    except ValueError:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def _serialize_doc(doc: dict[str, Any]) -> dict[str, Any]:
    clean = dict(doc)
    if "_id" in clean:
        clean["_id"] = str(clean["_id"])
    return clean


@asynccontextmanager
async def lifespan(_: FastAPI):
    # Create unique indexes when MongoDB is configured and reachable.
    if settings.mongodb_uri:
        try:
            ensure_sync_indexes(get_database())
        except Exception:
            pass
    yield
    close_client()


app = FastAPI(
    title="ASHA Connect API",
    version="1.0.0",
    description="FastAPI synchronization and authentication backend for ASHA Connect.",
    lifespan=lifespan,
)

origins = [o.strip() for o in settings.cors_origins.split(",") if o.strip()]
app.add_middleware(
    CORSMiddleware,
    allow_origins=origins or ["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/health")
def health_check() -> dict[str, Any]:
    """Confirms the FastAPI server and MongoDB Atlas connectivity."""
    db_ok = bool(settings.mongodb_uri) and ping_database()
    return {
        "status": "ok" if db_ok else "degraded",
        "database": settings.mongodb_db_name,
        "mongodb_connected": db_ok,
        "server_time": _utc_now_iso(),
    }


@app.post("/auth/login", response_model=LoginResponse)
def login(
    request: LoginRequest,
    db: Database[Any] = Depends(get_database),
) -> LoginResponse:
    """Authenticates an ASHA worker against `asha_health_db.users`."""
    identifier = request.identifier.strip()
    user_doc = db["users"].find_one(
        {
            "$or": [
                {"phone_number": identifier},
                {"asha_id": identifier},
                {"email": identifier},
                {"id": identifier},
            ],
            "deleted_at": None,
        }
    )

    if not user_doc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid credentials.",
        )

    stored_hash = str(user_doc.get("password_hash") or user_doc.get("password") or "")
    if not verify_password(request.password, stored_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid credentials.",
        )

    user_id = str(user_doc.get("id") or user_doc.get("_id"))
    role = str(user_doc.get("role") or "asha_worker")
    phone = str(user_doc.get("phone_number") or "")
    full_name = str(user_doc.get("full_name") or "")
    asha_id = str(user_doc.get("asha_id") or "")
    ward = str(user_doc.get("ward") or "")
    local_body = str(user_doc.get("local_body") or "")

    # Enrich profile from existing `asha_workers` collection if available.
    worker_doc = db["asha_workers"].find_one(
        {"$or": [{"user_id": user_id}, {"phone_number": phone}, {"id": user_id}]}
    )
    if worker_doc:
        asha_id = asha_id or str(worker_doc.get("asha_id") or worker_doc.get("id") or "")
        ward = ward or str(worker_doc.get("ward") or "")
        local_body = local_body or str(worker_doc.get("local_body") or "")

    token = create_access_token(
        subject=user_id,
        extra_claims={"role": role, "full_name": full_name},
    )

    return LoginResponse(
        access_token=token,
        token_type="bearer",
        user=UserResponse(
            id=user_id,
            full_name=full_name,
            phone_number=phone,
            role=role,
            asha_id=asha_id,
            ward=ward,
            local_body=local_body,
        ),
    )


@app.post("/sync/push", response_model=SyncPushResponse)
def sync_push(
    body: SyncPushRequest,
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database[Any] = Depends(get_database),
) -> SyncPushResponse:
    """Applies queued offline changes idempotently into MongoDB Atlas.

    - Strictly allow-lists `entity_type` to the 5 core collections.
    - Deduplicates using `id` (UUID generated on the phone).
    - Skips stale retries when the server already has a newer `updated_at`.
    - Handles deletes using soft deletion (`deleted_at`).
    """
    server_time = _utc_now_iso()
    user_id = str(current_user["sub"])
    results: list[SyncItemResult] = []

    for item in body.items:
        if item.entity_type not in SYNC_COLLECTIONS:
            results.append(
                SyncItemResult(
                    queue_id=item.queue_id,
                    entity_type=item.entity_type,
                    entity_id=item.entity_id,
                    status="failed",
                    error=f"Unsupported entity_type: {item.entity_type}",
                )
            )
            continue

        try:
            collection = db[item.entity_type]
            payload = dict(item.payload)
            payload.pop("_id", None)
            payload["id"] = item.entity_id
            payload["updated_at"] = payload.get("updated_at") or server_time
            payload["synced_at"] = server_time
            payload["synced_by_user_id"] = user_id

            if item.operation == "delete":
                payload["deleted_at"] = payload.get("deleted_at") or server_time

            existing = collection.find_one({"id": item.entity_id})
            if existing is not None:
                incoming_dt = _parse_iso(payload.get("updated_at"))
                existing_dt = _parse_iso(existing.get("updated_at"))
                if incoming_dt and existing_dt and incoming_dt < existing_dt:
                    # Server already has a newer edit; treat safely as synced.
                    results.append(
                        SyncItemResult(
                            queue_id=item.queue_id,
                            entity_type=item.entity_type,
                            entity_id=item.entity_id,
                            status="synced",
                        )
                    )
                    continue

            collection.update_one(
                {"id": item.entity_id},
                {"$set": payload},
                upsert=True,
            )

            results.append(
                SyncItemResult(
                    queue_id=item.queue_id,
                    entity_type=item.entity_type,
                    entity_id=item.entity_id,
                    status="synced",
                )
            )
        except Exception as exc:
            results.append(
                SyncItemResult(
                    queue_id=item.queue_id,
                    entity_type=item.entity_type,
                    entity_id=item.entity_id,
                    status="failed",
                    error=str(exc),
                )
            )

    return SyncPushResponse(results=results, server_time=server_time)


@app.get("/sync/pull", response_model=SyncPullResponse)
def sync_pull(
    since: str | None = Query(default=None, description="ISO-8601 UTC timestamp"),
    current_user: dict[str, Any] = Depends(get_current_user),
    db: Database[Any] = Depends(get_database),
) -> SyncPullResponse:
    """Returns documents changed since `since` across the 5 core collections."""
    del current_user  # Verified by dependency
    query: dict[str, Any] = {}
    if since:
        query["updated_at"] = {"$gt": since}

    data: dict[str, list[dict[str, Any]]] = {}
    for collection_name in SYNC_COLLECTIONS:
        docs = db[collection_name].find(query)
        data[collection_name] = [_serialize_doc(doc) for doc in docs]

    return SyncPullResponse(server_time=_utc_now_iso(), data=data)
