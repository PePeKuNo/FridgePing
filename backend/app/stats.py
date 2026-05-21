from redis import Redis
from redis.exceptions import RedisError

from .config import get_settings


settings = get_settings()
redis_client = Redis.from_url(settings.redis_url, decode_responses=True)


def redis_available() -> bool:
    try:
        return bool(redis_client.ping())
    except RedisError:
        return False


def record_request(path: str) -> None:
    try:
        pipe = redis_client.pipeline()
        pipe.incr("stats:requests:total")
        pipe.zincrby("stats:requests:paths", 1, path)
        pipe.execute()
    except RedisError:
        return


def record_item_created() -> None:
    try:
        redis_client.incr("stats:items:created")
    except RedisError:
        return


def get_stats() -> dict:
    try:
        path_scores = redis_client.zrevrange("stats:requests:paths", 0, 4, withscores=True)
        return {
            "total_requests": int(redis_client.get("stats:requests:total") or 0),
            "items_created": int(redis_client.get("stats:items:created") or 0),
            "top_paths": {path: int(score) for path, score in path_scores},
        }
    except RedisError:
        return {"total_requests": 0, "items_created": 0, "top_paths": {}}
