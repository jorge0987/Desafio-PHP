#!/usr/bin/env bash
# Confere a imagem desafio-php:local com o compose: rotas, saturação, queda e desligamento.
set -euo pipefail
cd "$(dirname "$0")/.."

export PORT=${PORT:-8080} INTERNAL_PORT=${INTERNAL_PORT:-8081}
compose() { docker compose -f app/docker-compose.yml "$@"; }
finish() {
    local status=$?
    [ "$status" -eq 0 ] || compose logs --tail 50
    compose down > /dev/null 2>&1
    exit "$status"
}
trap finish EXIT
code() { curl -s -o /dev/null -m "${2:-5}" -w '%{http_code}' "http://localhost:$1" || true; }
fail() { echo "FALHOU: $*" >&2; exit 1; }
value() { awk -v name="$1" '$1 == name || index($1, name "{") == 1 {print $2; exit}' <<< "$2"; }

compose up -d --no-build --wait
curl -fsS --retry 20 --retry-delay 1 --retry-all-errors -o /dev/null "http://localhost:$INTERNAL_PORT/started"
docker run --rm --network host -v "$PWD/tests/k6:/k6:ro" grafana/k6:2.4.0 run --quiet --summary-mode=disabled \
    -e BASE_URL="http://localhost:$PORT" /k6/smoke.js
echo "ok: rotas"

for _ in $(seq 20); do curl -s -o /dev/null "http://localhost:$PORT/stress?ms=4000" & done
sleep 1
metrics=$(curl -fsS -m 2 "http://localhost:$INTERNAL_PORT/metrics") || fail "sem métricas com o PHP todo ocupado"
[ "$(value phpfpm_active_processes "$metrics")" = 8 ] || fail "deveriam aparecer 8 processos ocupados: $metrics"
[ "$(value phpfpm_listen_queue "$metrics")" -gt 0 ] || fail "deveria aparecer fila: $metrics"
[ "$(code "$INTERNAL_PORT/livez")" = 200 ] || fail "a liveness caiu com o PHP ocupado"
[ "$(code "$INTERNAL_PORT/ready")" = 200 ] || fail "um pico de carga tiraria o pod do balanceamento"
echo "ok: métricas e probes com todos os processos ocupados"
sleep 11

slow=$(mktemp)
curl -s -m 9 -w '%{http_code}' -o /dev/null "http://localhost:$PORT/stress?ms=3000" > "$slow" & pid=$!
sleep 1
compose stop --timeout 20 php > /dev/null 2>&1
wait $pid
[ "$(cat "$slow")" = 200 ] || fail "o desligamento cortou um pedido em andamento"
[ "$(code "$INTERNAL_PORT/ready")" = 502 ] || fail "o pod continuaria no balanceamento sem PHP"
[ "$(code "$INTERNAL_PORT/livez")" = 200 ] || fail "a liveness não pode depender do PHP"
echo "ok: desligamento e queda do PHP"
