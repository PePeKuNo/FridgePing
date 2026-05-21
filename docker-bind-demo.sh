#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

mkdir -p shared-data
printf 'hello from host\n' > shared-data/hello.txt

export DOCKER_CONFIG="$SCRIPT_DIR/.docker-local"
mkdir -p "$DOCKER_CONFIG"
if [ ! -f "$DOCKER_CONFIG/config.json" ]; then
  printf '{"auths":{}}\n' > "$DOCKER_CONFIG/config.json"
fi

docker run --rm -it \
  -v "$SCRIPT_DIR/shared-data:/app" \
  alpine sh
