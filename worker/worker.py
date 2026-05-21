import os
import signal
import socket
import time


def can_connect(host: str, port: int) -> bool:
    try:
        with socket.create_connection((host, port), timeout=3):
            return True
    except OSError:
        return False


worker_id = os.getenv("WORKER_ID", "worker")
postgres_host = os.getenv("POSTGRES_HOST", "postgres")
postgres_port = int(os.getenv("POSTGRES_PORT", "5432"))
redis_host = os.getenv("REDIS_HOST", "redis")
redis_port = int(os.getenv("REDIS_PORT", "6379"))
running = True


def shutdown(signum, frame):
    global running
    print(f"{worker_id}: received signal {signum}, shutting down", flush=True)
    running = False


signal.signal(signal.SIGTERM, shutdown)
signal.signal(signal.SIGINT, shutdown)

print(f"{worker_id}: started", flush=True)

while running:
    postgres_ok = can_connect(postgres_host, postgres_port)
    redis_ok = can_connect(redis_host, redis_port)
    print(
        f"{worker_id}: postgres={postgres_ok} redis={redis_ok}",
        flush=True,
    )
    time.sleep(10)

print(f"{worker_id}: stopped", flush=True)
