#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

container="${1:-postgres}"
database="${2:-postgres}"
user="${3:-postgres}"
backup_file="${4:-artifacts/postgres-backup.sql}"

mkdir -p "$(dirname "$backup_file")"

docker exec "$container" pg_dump -U "$user" "$database" > "$backup_file"

echo "Backup created: $backup_file"
