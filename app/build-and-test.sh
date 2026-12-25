#!/bin/bash

# Constrói a imagem, sobe o compose e confere as rotas.
set -euo pipefail
cd "$(dirname "$0")"

trap 'docker compose down' EXIT
docker compose up -d --build

for route in health ready ping info metrics; do
    curl -fsS --retry 20 --retry-delay 1 --retry-all-errors -o /dev/null "http://localhost:8080/$route"
    echo "/$route ok"
done
