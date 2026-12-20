#!/usr/bin/env bash
# Run on the VM (as ubuntu): writes .env + inputs/conf.yaml, then starts the stack behind Caddy.
# Asks for secrets interactively so they never appear in shell history or the repo.
set -euo pipefail
cd "$(dirname "$0")/.."

IP=$(curl -fsS https://api.ipify.org)
SITE_HOST="${IP//./-}.sslip.io"

read -rp  "IBKR username: " IBKR_USER
read -rsp "IBKR password: " IBKR_PASS; echo
read -rp  "Dashboard login username [admin]: " WEB_USER; WEB_USER=${WEB_USER:-admin}
read -rsp "Dashboard login password: " WEB_PASS; echo

HASH_B64=$(docker run --rm caddy:2 caddy hash-password --plaintext "$WEB_PASS" | tr -d '\n' | base64 -w0)

umask 077
cat > .env <<ENV
IBEAM_ACCOUNT=$IBKR_USER
IBEAM_PASSWORD=$IBKR_PASS
IBEAM_INPUTS_DIR=/srv/inputs/
NODE_ENV=production
BUILD_MODE=production
STDIN_OPEN=false
SITE_HOST=$SITE_HOST
BASIC_AUTH_USER=$WEB_USER
BASIC_AUTH_HASH_B64=$HASH_B64
ENV
[ -f inputs/conf.yaml ] || cp inputs/conf.yaml.example inputs/conf.yaml

docker compose -f docker-compose.yml -f deploy/docker-compose.cloud.yml up -d --build
echo
echo "Open https://$SITE_HOST (user: $WEB_USER). Approve the IBKR 2FA push on your phone."
echo "Logs: docker compose -f docker-compose.yml -f deploy/docker-compose.cloud.yml logs -f ibeam"
