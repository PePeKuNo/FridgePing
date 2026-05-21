#!/usr/bin/env bash
set -euo pipefail

container="${1:-postgres}"
database="${2:-postgres}"
user="${3:-postgres}"
backup_file="${4:-artifacts/postgres-backup.sql}"

if [ ! -f "$backup_file" ]; then
  echo "Backup file not found: $backup_file" >&2
  exit 1
fi

docker exec -i "$container" psql -U "$user" "$database" < "$backup_file"

echo "Backup restored from: $backup_file"
