import logging
import re
from typing import Any, Optional

import certifi
from pymongo import ASCENDING, MongoClient
from pymongo.database import Database

from .config import settings

logger = logging.getLogger(__name__)

# Allowed collections that the mobile app can synchronize.
SYNC_COLLECTIONS = (
    "households",
    "beneficiaries",
    "health_records",
    "visit_logs",
    "medicine_records",
)

_client: Optional[MongoClient[Any]] = None


def get_client() -> MongoClient[Any]:
    global _client
    if _client is None:
        if not settings.mongodb_uri:
            raise RuntimeError(
                "MONGODB_URI is not configured. Copy backend/.env.example to "
                "backend/.env and set your MongoDB Atlas connection string."
            )
        kwargs: dict[str, Any] = {"serverSelectionTimeoutMS": 5000}
        if settings.mongodb_uri.startswith("mongodb+srv://"):
            kwargs["tlsCAFile"] = certifi.where()
        _client = MongoClient(settings.mongodb_uri, **kwargs)
    return _client


def get_database() -> Database[Any]:
    """FastAPI dependency returning the existing `asha_health_db` database."""
    return get_client()[settings.mongodb_db_name]


def ensure_sync_indexes(db: Database[Any]) -> None:
    """Creates unique idempotency indexes on `id` for synced collections."""
    for name in SYNC_COLLECTIONS:
        db[name].create_index([("id", ASCENDING)], unique=True, sparse=True)
        db[name].create_index([("updated_at", ASCENDING)])


def ping_database() -> bool:
    try:
        get_client().admin.command("ping")
        return True
    except Exception as exc:
        message = str(exc)
        for secret in (settings.mongodb_uri, settings.jwt_secret_key):
            if secret:
                message = message.replace(secret, "<redacted>")
        message = re.sub(
            r"(?i)mongodb(?:\+srv)?://[^\s\"'<>]+",
            "mongodb://<redacted>",
            message,
        )
        message = re.sub(
            r"(?i)\b[a-z0-9-]+(?:\.[a-z0-9-]+)*\.mongodb\.net(?::\d+)?\b",
            "<atlas-host>",
            message,
        )
        message = re.sub(
            r"(?i)\b(username|user|password|passwd|pwd)\b\s*[:=]\s*[^,\s;]+",
            r"\1=<redacted>",
            message,
        )
        logger.warning("MongoDB ping failed (%s): %s", type(exc).__name__, message[:500])
        return False


def close_client() -> None:
    global _client
    if _client is not None:
        _client.close()
        _client = None
