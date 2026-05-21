#!/usr/bin/env bash
set -euo pipefail

SERVICE="postgres"

if [ $# -ne 1 ]; then
  echo "Usage: ./restore.sh backups/file.tar.gz"
  exit 1
fi

ARCHIVE="$1"

if [ ! -f "$ARCHIVE" ]; then
  echo "[ERROR] Archive not found: $ARCHIVE"
  exit 1
fi

VOLUME="$(docker inspect "$(docker compose ps -q "$SERVICE")" \
  --format '{{range .Mounts}}{{if eq .Destination "/var/lib/postgresql/data"}}{{.Name}}{{end}}{{end}}')"

echo "[INFO] Stopping postgres..."
docker compose stop "$SERVICE"

echo "[INFO] Cleaning volume: $VOLUME"
docker run --rm \
  -v "$VOLUME":/volume \
  postgres:16-alpine \
  sh -c "rm -rf /volume/* /volume/.[!.]* /volume/..?* 2>/dev/null || true"

echo "[INFO] Restoring archive: $ARCHIVE"
docker run --rm \
  -v "$VOLUME":/volume \
  -v "$(pwd)/$(dirname "$ARCHIVE")":/backup \
  postgres:16-alpine \
  tar -xzf "/backup/$(basename "$ARCHIVE")" -C /volume

echo "[INFO] Starting postgres..."
docker compose up -d "$SERVICE"

echo "[INFO] Verifying database..."
for i in {1..20}; do
  if docker compose exec -T postgres pg_isready -U fridgeping -d fridgeping >/dev/null 2>&1; then
    echo "[OK] Database is available after restore"
    exit 0
  fi
  sleep 2
done

echo "[ERROR] Database is not available after restore"
exit 1
