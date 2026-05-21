#!/usr/bin/env bash
set -euo pipefail

VOLUMES=$(docker compose config --volumes)

for short_name in $VOLUMES; do
  volume="$(docker volume ls --format '{{.Name}}' | grep "_${short_name}$" | head -n 1 || true)"

  if [ -z "$volume" ]; then
    echo "Volume not found: $short_name"
    echo "-----------------------------"
    continue
  fi

  mountpoint="$(docker volume inspect "$volume" --format '{{.Mountpoint}}')"

  size="$(docker run --rm \
    -v "$volume":/volume:ro \
    postgres:16-alpine \
    sh -c "du -sh /volume 2>/dev/null | cut -f1")"

  containers="$(docker ps -a --filter volume="$volume" --format '{{.Names}}' | paste -sd ', ' -)"

  echo "Volume: $volume"
  echo "Host location: $mountpoint"
  echo "Size: $size"
  echo "Used by: ${containers:-none}"
  echo "-----------------------------"
done
