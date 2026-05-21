#!/usr/bin/env bash
set -euo pipefail

export MSYS_NO_PATHCONV=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo ""
echo "========================================"
echo "  Docker Network Lab"
echo "  Advanced Configuration"
echo "========================================"
echo ""

echo "[INFO] Step 1: Cleaning up old lab containers and networks..."
for c in nginx backend_1 backend_2 worker redis postgres test-alpine-1 test-alpine-2 host-demo none-demo; do
  docker rm -f "$c" >/dev/null 2>&1 || true
done

for net in proxy-net app-net db-net custom-dns-test; do
  docker network rm "$net" >/dev/null 2>&1 || true
done
echo "[OK] Old lab resources removed"

echo "[INFO] Step 2: Creating persistent volumes and bind mount artifacts..."
docker volume create postgres_data >/dev/null
docker volume create redis_data >/dev/null
mkdir -p "$SCRIPT_DIR/artifacts"
echo "hello from host" > "$SCRIPT_DIR/artifacts/host-bind.txt"
echo "[OK] Volumes and bind mount artifact are ready"

echo "[INFO] Step 3: Creating three bridge networks with custom subnets..."
create_net() {
  local name="$1" subnet="$2" gw="$3"
  docker network create --driver bridge --subnet "$subnet" --gateway "$gw" "$name" >/dev/null
  echo "[OK] Network created: $name ($subnet, gateway: $gw)"
}

create_net proxy-net 172.30.0.0/16 172.30.0.1
create_net app-net 172.31.0.0/16 172.31.0.1
create_net db-net 172.32.0.0/16 172.32.0.1

echo "[INFO] Step 4: Building Docker images..."
docker build -q -t backend:latest backend/ >/dev/null
echo "[OK] Built: backend:latest"
docker build -q -t worker:latest worker/ >/dev/null
echo "[OK] Built: worker:latest"
docker build -q -t frontend:latest frontend/ >/dev/null
echo "[OK] Built: frontend:latest"

echo "[INFO] Step 5: Starting database and cache..."
docker run -d --name postgres --network db-net --ip 172.32.0.10 \
  -e POSTGRES_PASSWORD=postgres \
  -v postgres_data:/var/lib/postgresql/data \
  postgres:13 >/dev/null
echo "[OK] postgres: db-net 172.32.0.10"

echo "[INFO] Waiting for postgres to accept connections..."
until docker exec postgres pg_isready -U postgres >/dev/null 2>&1; do
  sleep 1
done
echo "[OK] postgres is ready"

docker run -d --name redis --network app-net --ip 172.31.0.10 \
  -v redis_data:/data \
  redis:6 >/dev/null
echo "[OK] redis: app-net 172.31.0.10"

echo "[INFO] Waiting for redis to accept connections..."
until docker exec redis redis-cli ping >/dev/null 2>&1; do
  sleep 1
done
echo "[OK] redis is ready"

echo "[INFO] Step 6: Starting two backend instances..."
docker run -d --name backend_1 --hostname backend_1 --restart on-failure:5 --network proxy-net --ip 172.30.0.11 \
  --mac-address "02:42:ac:1e:00:11" \
  -e PORT=3000 \
  -e BACKEND_INSTANCE=backend_1 \
  -e POSTGRES_HOST=172.32.0.10 \
  -e POSTGRES_PORT=5432 \
  -e POSTGRES_DB=postgres \
  -e POSTGRES_USER=postgres \
  -e POSTGRES_PASSWORD=postgres \
  -e REDIS_URL=redis://172.31.0.10:6379/0 \
  backend:latest >/dev/null
docker network connect --ip 172.32.0.11 db-net backend_1 >/dev/null
docker network connect --ip 172.31.0.11 app-net backend_1 >/dev/null
echo "[OK] backend_1: proxy-net, db-net, app-net"

docker run -d --name backend_2 --hostname backend_2 --restart on-failure:5 --network proxy-net --ip 172.30.0.12 \
  --mac-address "02:42:ac:1e:00:12" \
  -e PORT=3000 \
  -e BACKEND_INSTANCE=backend_2 \
  -e POSTGRES_HOST=172.32.0.10 \
  -e POSTGRES_PORT=5432 \
  -e POSTGRES_DB=postgres \
  -e POSTGRES_USER=postgres \
  -e POSTGRES_PASSWORD=postgres \
  -e REDIS_URL=redis://172.31.0.10:6379/0 \
  backend:latest >/dev/null
docker network connect --ip 172.32.0.12 db-net backend_2 >/dev/null
docker network connect --ip 172.31.0.12 app-net backend_2 >/dev/null
echo "[OK] backend_2: proxy-net, db-net, app-net"

echo "[INFO] Step 7: Starting worker without proxy access..."
docker run -d --name worker --network app-net --ip 172.31.0.20 \
  -e WORKER_ID=worker \
  -e POSTGRES_HOST=172.32.0.10 \
  -e POSTGRES_PORT=5432 \
  -e REDIS_HOST=172.31.0.10 \
  -e REDIS_PORT=6379 \
  worker:latest >/dev/null
docker network connect --ip 172.32.0.20 db-net worker >/dev/null
echo "[OK] worker: app-net, db-net; not connected to proxy-net"

echo "[INFO] Step 8: Starting nginx load balancer..."
docker run -d --name nginx --network proxy-net --ip 172.30.0.10 -p 80:8080 \
  -v "$SCRIPT_DIR/frontend/nginx.lab.conf:/etc/nginx/conf.d/default.conf:ro" \
  -v "$SCRIPT_DIR/artifacts/host-bind.txt:/usr/share/nginx/html/host-bind.txt:ro" \
  frontend:latest >/dev/null
echo "[OK] nginx: proxy-net 172.30.0.10, host port 80 -> container port 8080"

echo "[INFO] Step 9: Starting DNS and network-mode demo containers..."
docker network create --driver bridge custom-dns-test >/dev/null
docker run -d --name test-alpine-1 --network custom-dns-test redis:6 sleep 300 >/dev/null
docker run -d --name test-alpine-2 --network custom-dns-test redis:6 sleep 300 >/dev/null
docker run -d --name host-demo --network host redis:6 sleep 300 >/dev/null || true
docker run -d --name none-demo --network none redis:6 sleep 300 >/dev/null
echo "[OK] Demo containers created"

echo ""
echo "========================================"
echo "  VERIFICATION REPORT"
echo "========================================"

echo ""
echo "1. Three networks with custom subnets and gateways:"
for net in proxy-net app-net db-net; do
  subnet=$(docker network inspect "$net" --format='{{range .IPAM.Config}}{{.Subnet}}{{end}}')
  gateway=$(docker network inspect "$net" --format='{{range .IPAM.Config}}{{.Gateway}}{{end}}')
  echo "[OK] $net: subnet=$subnet gateway=$gateway"
done

echo ""
echo "2. Container assignment:"
for net in proxy-net app-net db-net; do
  echo "$net:"
  docker network inspect "$net" --format='{{range .Containers}}  {{.Name}} {{.IPv4Address}}{{"\n"}}{{end}}'
done

echo ""
echo "3. Isolation checks:"
if docker exec nginx ping -c 1 -W 1 postgres >/dev/null 2>&1; then
  echo "[ERROR] nginx can reach postgres"
else
  echo "[OK] nginx cannot reach postgres"
fi

if docker exec backend_1 python -c "import socket; socket.create_connection(('postgres', 5432), 2).close()" >/dev/null 2>&1; then
  echo "[OK] backend_1 can reach postgres:5432 by DNS name"
else
  echo "[ERROR] backend_1 cannot reach postgres:5432"
fi

if docker exec backend_1 python -c "import socket; socket.create_connection(('redis', 6379), 2).close()" >/dev/null 2>&1; then
  echo "[OK] backend_1 can reach redis:6379 by DNS name"
else
  echo "[ERROR] backend_1 cannot reach redis:6379"
fi

if [ "$(docker port worker 2>/dev/null | wc -l)" -eq 0 ]; then
  echo "[OK] worker has no published ports"
else
  echo "[WARNING] worker has published ports"
fi

if docker inspect worker --format='{{json .NetworkSettings.Networks}}' 2>/dev/null | grep -q '"proxy-net"'; then
  echo "[ERROR] worker is connected to proxy-net"
else
  echo "[OK] worker is not connected to proxy-net"
fi

echo ""
echo "4. Nginx upstream:"
docker exec nginx sh -c "grep -A 4 upstream /etc/nginx/conf.d/default.conf" | sed 's/^/  /'

echo ""
echo "5. Load balancing distribution:"
sleep 8
declare -A instances
for i in {1..20}; do
  instance=$(curl -s -H "Connection: close" -D - -o /dev/null http://localhost/health 2>/dev/null | grep -i "X-Backend-Instance:" | awk '{print $2}' | tr -d '\r')
  instance=${instance:-unknown}
  instances["$instance"]=$((${instances["$instance"]:-0} + 1))
done
for instance in "${!instances[@]}"; do
  echo "  $instance: ${instances[$instance]} requests"
done

echo ""
echo "6. DNS in custom bridge network:"
if docker exec test-alpine-1 getent hosts test-alpine-2 >/dev/null 2>&1; then
  echo "[OK] custom Docker DNS resolves container names"
else
  echo "[ERROR] DNS test failed"
fi

echo ""
echo "7. Static IP and MAC:"
docker inspect backend_1 --format='backend_1 proxy IP={{index .NetworkSettings.Networks "proxy-net" "IPAddress"}} MAC={{index .NetworkSettings.Networks "proxy-net" "MacAddress"}}'
docker inspect backend_2 --format='backend_2 proxy IP={{index .NetworkSettings.Networks "proxy-net" "IPAddress"}} MAC={{index .NetworkSettings.Networks "proxy-net" "MacAddress"}}'

echo ""
echo "8. Bind mount:"
container_content=$(docker exec nginx cat /usr/share/nginx/html/host-bind.txt)
host_content=$(cat "$SCRIPT_DIR/artifacts/host-bind.txt")
if [ "$container_content" = "$host_content" ]; then
  echo "[OK] bind mount shows the same file on host and inside container"
else
  echo "[ERROR] bind mount content mismatch"
fi

echo "changed from host at $(date +%H:%M:%S)" > "$SCRIPT_DIR/artifacts/host-bind.txt"
if docker exec nginx cat /usr/share/nginx/html/host-bind.txt | grep -q "changed from host"; then
  echo "[OK] live bind mount update is visible in container"
fi
echo "hello from host" > "$SCRIPT_DIR/artifacts/host-bind.txt"

echo ""
echo "9. Network modes:"
if docker exec none-demo ip addr 2>/dev/null | grep -E '^[0-9]+:' | grep -v lo >/dev/null; then
  echo "[ERROR] none-demo has non-loopback interfaces"
else
  echo "[OK] none-demo has only loopback"
fi

if docker ps --filter "name=host-demo" --filter "status=running" --format "{{.Names}}" | grep -q host-demo; then
  echo "[OK] host-demo is running with --network host"
else
  echo "[WARNING] host network mode may be unavailable in this Docker Desktop setup"
fi

echo ""
echo "========================================"
echo "  SETUP COMPLETE"
echo "========================================"
docker ps --filter "name=nginx|backend_1|backend_2|worker|redis|postgres|test-alpine|host-demo|none-demo" \
  --format "table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}"

echo ""
echo "Quick tests:"
echo "  curl http://localhost/items"
echo "  ./test-load-balancing.sh http://localhost/health 20"
echo "  docker exec nginx ping postgres        # should fail"
echo "  docker exec backend_1 python -c \"import socket; socket.create_connection(('postgres', 5432), 2).close()\""
echo "  docker exec test-alpine-1 getent hosts test-alpine-2"
echo "  docker network inspect proxy-net"
