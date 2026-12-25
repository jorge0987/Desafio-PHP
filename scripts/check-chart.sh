#!/usr/bin/env bash
# Confere o chart sem cluster: valores, esquema do Kubernetes e recusa de valores perigosos.
set -euo pipefail
cd "$(dirname "$0")/.."

CHART=helm/desafio-php
SCHEMAS='https://raw.githubusercontent.com/datreeio/CRDs-catalog/949aa8790a8382b195262b7b0655f7c91989fb62/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
CACHE=$(mktemp -d)
trap 'rm -rf "$CACHE"' EXIT
render() { helm template desafio "$CHART" --namespace desafio-php --kube-version 1.37.0 "$@"; }

for values in deploy/local/values.yaml deploy/argocd/values.yaml; do
    echo "== $values"
    helm lint --quiet "$CHART" --values "$values" --set image.tag=teste
    render --values "$values" --set image.tag=teste > "$CACHE/chart.yaml"
    # O download de um esquema pode falhar. O cache guarda os que já vieram.
    for try in 1 2 3; do
        if kubeconform -strict -summary -cache "$CACHE" -kubernetes-version 1.36.0 \
            -schema-location default -schema-location "$SCHEMAS" "$CACHE/chart.yaml"; then break; fi
        [ "$try" -lt 3 ] || exit 1
        sleep 10
    done
done

refuse() { # motivo, opções
    local reason=$1; shift
    if render --values deploy/local/values.yaml "$@" > /dev/null 2>&1; then
        echo "o chart aceitou: $reason" >&2; exit 1
    fi
    echo "recusado: $reason"
}
refuse "imagem sem versão"
refuse "tag latest" --set image.tag=latest
refuse "uma réplica só" --set image.tag=x --set autoscaling.minReplicas=1
refuse "campo com erro de digitação" --set image.tag=x --set php.maxChildrem=5
refuse "canary sem rota" --set image.tag=x --set route.enabled=false
