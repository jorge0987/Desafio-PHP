#!/bin/bash

# Instala, consulta, volta ou remove a aplicação no cluster do contexto atual do kubectl.
# Uso: [IMAGE_REGISTRY=endereco] ./scripts/helm-deploy.sh <deploy|status|rollback|delete> <staging|production> [tag]
# Usa os mesmos releases e namespaces do workflow application.yml.
set -euo pipefail
cd "$(dirname "$0")/.."

usage() {
    sed -n '4p' "$0" >&2
    exit 1
}

case "${2:-}" in
    staging) RELEASE=laravel-staging NAMESPACE=laravel-staging ;;
    production) RELEASE=laravel-app NAMESPACE=laravel ;;
    *) usage ;;
esac

echo "Contexto: $(kubectl config current-context) | release: $RELEASE | namespace: $NAMESPACE"

case "$1" in
    deploy)
        helm upgrade --install "$RELEASE" helm/laravel-app \
            --namespace "$NAMESPACE" --create-namespace \
            --set global.imageRegistry="${IMAGE_REGISTRY:-}" \
            --set image.tag="${3:?informe a tag da imagem}" \
            --set app.environment="$2" \
            --atomic --timeout 10m
        ;;
    status)
        helm status "$RELEASE" -n "$NAMESPACE"
        kubectl get pods,svc,hpa -n "$NAMESPACE" -l app.kubernetes.io/instance="$RELEASE"
        ;;
    rollback) helm rollback "$RELEASE" -n "$NAMESPACE" --wait ;;
    delete) helm uninstall "$RELEASE" -n "$NAMESPACE" ;;
    *) usage ;;
esac
