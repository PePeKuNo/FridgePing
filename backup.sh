#!/usr/bin/env bash
set -euo pipefail

SERVICE="postgres"
BACKUP_DIR="./backups"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"

mkdir -p "$BACKUP_DIR"

VOLUME="$(docker inspect "$(docker compose ps -q "$SERVICE")" \
  --format '{{range .Mounts}}{{if eq .Destination "/var/lib/postgresql/data"}}{{.Name}}{{end}}{{end}}')"

BACKUP_FILE="$BACKUP_DIR/${VOLUME}_${TIMESTAMP}.tar.gz"

echo "[INFO] Stopping postgres..."
docker compose stop "$SERVICE"

echo "[INFO] Creating backup from volume: $VOLUME"
docker run --rm \
  -v "$VOLUME":/volume:ro \
  -v "$(pwd)/$BACKUP_DIR":/backup \
  postgres:16-alpine \
  tar -czf "/backup/$(basename "$BACKUP_FILE")" -C /volume .

echo "[INFO] Starting postgres..."
docker compose up -d "$SERVICE"

echo "[OK] Backup created: $BACKUP_FILE"

