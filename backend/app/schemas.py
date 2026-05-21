from datetime import date, datetime

from pydantic import BaseModel, ConfigDict, Field


class ItemCreate(BaseModel):
    name: str = Field(min_length=1, max_length=120)
    expires_at: date
    quantity: int = Field(default=1, ge=1, le=999)


class ItemRead(BaseModel):
    id: int
    name: str
    quantity: int
    expires_at: date
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class HealthRead(BaseModel):
    status: str
    postgres: bool
    redis: bool


class StatsRead(BaseModel):
    total_requests: int
    items_created: int
    top_paths: dict[str, int]
