#!/usr/bin/env bash
# Confere a consulta que decide a entrega e os alertas, com dados simulados.
# Precisa de docker, helm e python3 com PyYAML.
set -euo pipefail
cd "$(dirname "$0")/.."

dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
helm template desafio helm/desafio-php --namespace desafio-php --values deploy/local/values.yaml --set image.tag=teste \
    | python3 tests/prometheus/cases.py "$dir"
chmod -R a+rX "$dir"
docker run --rm --volume "$dir:/t:ro" --workdir /t --entrypoint promtool quay.io/prometheus/prometheus:v3.17.0 test rules cases.yaml
