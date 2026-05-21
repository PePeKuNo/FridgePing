from contextlib import asynccontextmanager
from datetime import date, timedelta
from os import getenv

from fastapi import Depends, FastAPI, Query
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import inspect, select, text
from sqlalchemy.orm import Session
from sqlalchemy.exc import SQLAlchemyError

from app.config import get_settings
from app.database import Base, engine, get_db
from app.models import Item
from app.schemas import HealthRead, ItemCreate, ItemRead, StatsRead
from app.stats import get_stats, record_item_created, record_request, redis_available


settings = get_settings()


@asynccontextmanager
async def lifespan(app: FastAPI):
    Base.metadata.create_all(bind=engine)
    ensure_schema()
    yield


def ensure_schema() -> None:
    columns = {column["name"] for column in inspect(engine).get_columns("items")}
    with engine.begin() as connection:
        if "quantity" not in columns:
            connection.execute(text("ALTER TABLE items ADD COLUMN quantity INTEGER NOT NULL DEFAULT 1"))
        if "created_at" not in columns:
            connection.execute(text("ALTER TABLE items ADD COLUMN created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()"))


app = FastAPI(title=settings.app_name, version="1.0.0", lifespan=lifespan)

app.add_middleware(
    CORSMiddleware,
    allow_origins=[settings.frontend_origin],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.middleware("http")
async def collect_stats(request, call_next):
    response = await call_next(request)
    response.headers["X-Backend-Instance"] = settings.backend_instance or getenv("HOSTNAME", "unknown")
    if request.url.path != "/health":
        record_request(request.url.path)
    return response


@app.get("/health", response_model=HealthRead)
def health(db: Session = Depends(get_db)) -> HealthRead:
    postgres_ok = True
    try:
        db.execute(text("SELECT 1"))
    except SQLAlchemyError:
        postgres_ok = False

    redis_ok = redis_available()
    return HealthRead(
        status="ok" if postgres_ok and redis_ok else "degraded",
        postgres=postgres_ok,
        redis=redis_ok,
    )


@app.get("/items", response_model=list[ItemRead])
def list_items(db: Session = Depends(get_db)) -> list[Item]:
    query = select(Item).order_by(Item.expires_at.asc(), Item.name.asc())
    return list(db.scalars(query))


@app.post("/items", response_model=ItemRead, status_code=201)
def create_item(payload: ItemCreate, db: Session = Depends(get_db)) -> Item:
    item = Item(name=payload.name.strip(), quantity=payload.quantity, expires_at=payload.expires_at)
    db.add(item)
    db.commit()
    db.refresh(item)
    record_item_created()
    return item


@app.get("/items/expiring", response_model=list[ItemRead])
def expiring_items(
    days: int = Query(default=settings.default_expiring_days, ge=0, le=365),
    db: Session = Depends(get_db),
) -> list[Item]:
    today = date.today()
    max_date = today + timedelta(days=days)
    query = (
        select(Item)
        .where(Item.expires_at >= today, Item.expires_at <= max_date)
        .order_by(Item.expires_at.asc(), Item.name.asc())
    )
    return list(db.scalars(query))


@app.get("/stats", response_model=StatsRead)
def stats() -> dict:
    return get_stats()


if __name__ == "__main__":
    import uvicorn

    uvicorn.run("app.main:app", host="0.0.0.0", port=8000)
