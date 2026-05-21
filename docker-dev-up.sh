#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

mkdir -p "$SCRIPT_DIR/.docker-local"
if [ ! -f "$SCRIPT_DIR/.docker-local/config.json" ]; then
  printf '{"auths":{}}\n' > "$SCRIPT_DIR/.docker-local/config.json"
fi

export DOCKER_CONFIG="$SCRIPT_DIR/.docker-local"
docker compose -f compose.dev.yaml up -d --build "$@"
