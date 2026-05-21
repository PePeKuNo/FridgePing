#!/usr/bin/env bash
set -euo pipefail

for c in nginx backend_1 backend_2 worker redis postgres test-alpine-1 test-alpine-2 host-demo none-demo; do
  docker rm -f "$c" >/dev/null 2>&1 || true
done

for net in proxy-net app-net db-net custom-dns-test; do
  docker network rm "$net" >/dev/null 2>&1 || true
done

echo "Docker lab containers and networks removed."
