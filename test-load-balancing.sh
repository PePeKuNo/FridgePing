#!/usr/bin/env bash
set -euo pipefail

url="${1:-http://localhost/health}"
count="${2:-20}"

echo "Testing $url with $count requests"

for i in $(seq 1 "$count"); do
  instance=$(curl -s -H "Connection: close" -D - -o /dev/null "$url" | grep -i "X-Backend-Instance:" | awk '{print $2}' | tr -d '\r')
  printf "%02d -> %s\n" "$i" "${instance:-unknown}"
done
