from typing import Any, Literal

from pydantic import BaseModel, Field


class LoginRequest(BaseModel):
    identifier: str = Field(..., min_length=1, description="ASHA ID, phone number, or email")
    password: str = Field(..., min_length=1)


class UserResponse(BaseModel):
    id: str
    full_name: str
    phone_number: str
    role: str
    asha_id: str = ""
    ward: str = ""
    local_body: str = ""


class LoginResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserResponse


class SyncItemRequest(BaseModel):
    queue_id: str = Field(..., min_length=1)
    entity_type: str = Field(..., min_length=1)
    entity_id: str = Field(..., min_length=1)
    operation: Literal["create", "update", "delete"]
    payload: dict[str, Any]


class SyncPushRequest(BaseModel):
    items: list[SyncItemRequest] = Field(default_factory=list)


class SyncItemResult(BaseModel):
    queue_id: str
    entity_type: str
    entity_id: str
    status: Literal["synced", "failed"]
    error: str | None = None


class SyncPushResponse(BaseModel):
    results: list[SyncItemResult]
    server_time: str


class SyncPullResponse(BaseModel):
    server_time: str
    data: dict[str, list[dict[str, Any]]]
