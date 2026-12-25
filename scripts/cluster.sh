#!/usr/bin/env bash
# Cria ou apaga um cluster local com tudo o que o chart usa.
# Uso: scripts/cluster.sh <up|down>
# Precisa de docker, k3d, kubectl e helm. Usa um kubeconfig próprio, em .kube/.
set -euo pipefail
cd "$(dirname "$0")/.."

export CLUSTER=${CLUSTER:-desafio-php}
export KUBECONFIG=$PWD/.kube/$CLUSTER
HTTP_PORT=${HTTP_PORT:-8088}
K3S=rancher/k3s:v1.37.4-k3s1

case "${1:-}" in
    up)
        mkdir -p .kube
        k3d cluster create "$CLUSTER" --image "$K3S" --servers 1 --agents 1 \
            --port "127.0.0.1:$HTTP_PORT:80@loadbalancer" \
            --volume "$PWD/deploy/local/traefik.yaml:/var/lib/rancher/k3s/server/manifests/traefik-config.yaml@server:0" \
            --k3s-node-label "topology.kubernetes.io/zone=a@server:0" \
            --k3s-node-label "topology.kubernetes.io/zone=b@agent:0" \
            --kubeconfig-update-default=false --wait --timeout 5m
        k3d kubeconfig get "$CLUSTER" > "$KUBECONFIG"
        chmod 600 "$KUBECONFIG"

        helm upgrade --install monitoring kube-prometheus-stack --version 96.9.5 \
            --repo https://prometheus-community.github.io/helm-charts \
            --namespace monitoring --create-namespace \
            --values deploy/local/prometheus-values.yaml --wait --timeout 10m
        helm upgrade --install argo-rollouts argo-rollouts --version 2.44.2 \
            --repo https://argoproj.github.io/argo-helm \
            --namespace argo-rollouts --create-namespace \
            --values deploy/local/rollouts-values.yaml --wait --timeout 10m
        helm upgrade --install argocd argo-cd --version 10.20.14 \
            --repo https://argoproj.github.io/argo-helm \
            --namespace argocd --create-namespace \
            --values deploy/local/argocd-values.yaml --wait --timeout 10m
        kubectl -n kube-system wait --for=create gateway/traefik-gateway --timeout 5m
        kubectl -n kube-system wait --for=condition=Programmed gateway/traefik-gateway --timeout 5m
        echo "Pronto. export KUBECONFIG=$KUBECONFIG"
        ;;
    down)
        k3d cluster delete "$CLUSTER"
        rm -f "$KUBECONFIG"
        ;;
    *)
        sed -n '3p' "$0" >&2
        exit 1
        ;;
esac
