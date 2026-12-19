#!/usr/bin/env bash
# Smoke test without IBKR credentials: iBeam gateway in Docker (no login) + Vite dev server on the host.
# Checks: lint/test/build, gateway up, Vite serves the app, /v1/api proxy reaches the gateway,
# and the gateway answers from IBKR (401 = reachable but not logged in).
# Usage: scripts/smoke-test.sh                  (Mac: full check, needs Docker + Node 22)
#        SMOKE_OFFLINE=1 scripts/smoke-test.sh   (cloud sandbox: everything except the IBKR round trip)
set -uo pipefail
cd "$(dirname "$0")/.."

HOST_PORT=${IBEAM_HOST_PORT:-5050}
VITE_PORT=${SMOKE_VITE_PORT:-3000}
PROJECT=ibkr-smoke
fail=0
pass() { echo "PASS  $1"; }
bad()  { echo "FAIL  $1"; fail=1; }

# Throwaway .env / conf.yaml so a real .env is never used or overwritten
WORK=$(mktemp -d)
printf 'IBEAM_ACCOUNT=none\nIBEAM_PASSWORD=none\nIBEAM_INPUTS_DIR=/srv/inputs/\nIBEAM_START_ACTIVE=false\n' > "$WORK/.env"
mkdir -p "$WORK/inputs" && cp inputs/conf.yaml.example "$WORK/inputs/conf.yaml"

cleanup() {
  [ -n "${VITE_PID:-}" ] && kill "$VITE_PID" 2>/dev/null
  docker rm -f "$PROJECT-ibeam" >/dev/null 2>&1
  rm -rf "$WORK"
}
trap cleanup EXIT

docker info >/dev/null 2>&1 || { echo "Docker is not running"; exit 1; }
[ -d node_modules ] || npm ci --silent

npm run lint --silent >/dev/null 2>&1 && pass "lint" || bad "lint"
npm test --silent >/dev/null 2>&1 && pass "unit tests" || bad "unit tests"
npm run build --silent >/dev/null 2>&1 && pass "build" || bad "build"

# iBeam image as pinned in docker-compose.yml; inactive = no login attempt
IMAGE=$(grep -m1 'image: voyz/ibeam' docker-compose.yml | awk '{print $2}')
docker rm -f "$PROJECT-ibeam" >/dev/null 2>&1
docker run -d --name "$PROJECT-ibeam" --env-file "$WORK/.env" -p "$HOST_PORT:5000" \
  -v "$WORK/inputs:/srv/inputs" "$IMAGE" >/dev/null || { bad "start iBeam"; exit 1; }
# Inactive iBeam does not start the gateway itself; start it directly with our conf.yaml
docker exec -d "$PROJECT-ibeam" sh -c 'cp /srv/inputs/conf.yaml /srv/clientportal.gw/root/conf.yaml && cd /srv/clientportal.gw && bin/run.sh root/conf.yaml >/tmp/gw.log 2>&1'

for _ in $(seq 1 60); do
  code=$(curl -sk -m 3 -o /dev/null -w '%{http_code}' "https://localhost:$HOST_PORT/demo")
  [ "$code" = "302" ] || [ "$code" = "200" ] && break; sleep 1
done
[ "$code" = "302" ] || [ "$code" = "200" ] && pass "gateway up on host port $HOST_PORT" || bad "gateway up (got $code)"

IBEAM_GATEWAY_URL="https://localhost:$HOST_PORT" npx vite --port "$VITE_PORT" --strictPort >"$WORK/vite.log" 2>&1 &
VITE_PID=$!
for _ in $(seq 1 30); do curl -s -m 2 -o /dev/null "http://localhost:$VITE_PORT/" && break; sleep 1; done
code=$(curl -s -m 5 -o /dev/null -w '%{http_code}' "http://localhost:$VITE_PORT/trend")
[ "$code" = "200" ] && pass "Vite serves the app" || bad "Vite serves the app (got $code)"

# 401 = proxy -> gateway -> IBKR round trip works, just not logged in. 000 = IBKR unreachable from here.
# SMOKE_OFFLINE=1 skips this check: needed in Claude Code cloud sessions, where containers have no direct
# egress and the gateway's HTTP client ignores proxy settings, so api.ibkr.com is never reachable.
if [ "${SMOKE_OFFLINE:-0}" = "1" ]; then
  echo "SKIP  proxy -> gateway -> api.ibkr.com (SMOKE_OFFLINE=1)"; exit $fail
fi
code=$(curl -s -m 20 -o /dev/null -w '%{http_code}' -X POST "http://localhost:$VITE_PORT/v1/api/iserver/auth/status")
case "$code" in
  401) pass "proxy -> gateway -> api.ibkr.com (401: not logged in, as expected)" ;;
  200) pass "proxy -> gateway -> api.ibkr.com (200: session authenticated)" ;;
  000) bad  "proxy -> gateway -> api.ibkr.com (timeout: is api.ibkr.com reachable from this network?)" ;;
  *)   bad  "proxy -> gateway -> api.ibkr.com (got $code)" ;;
esac

exit $fail
