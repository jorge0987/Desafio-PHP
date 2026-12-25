#!/usr/bin/env bash
# Cria ou apaga um cluster local com tudo o que o chart usa.
# Uso: scripts/cluster.sh <up|down>
# Precisa de docker, k3d, kubectl e helm. Usa um kubeconfig próprio, em .kube/.
# Com ARGOCD=false, não instala o Argo CD, usado só pelo teste "gitops".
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

        install() { # release chart versão repositório namespace valores
            helm upgrade --install "$1" "$2" --version "$3" --repo "$4" --namespace "$5" --create-namespace \
                --values "deploy/local/$6" --wait --timeout 8m
        }
        pids=()
        install monitoring kube-prometheus-stack 96.9.5 https://prometheus-community.github.io/helm-charts \
            monitoring prometheus-values.yaml & pids+=($!)
        install argo-rollouts argo-rollouts 2.44.2 https://argoproj.github.io/argo-helm \
            argo-rollouts rollouts-values.yaml & pids+=($!)
        if [ "${ARGOCD:-true}" = true ]; then
            install argocd argo-cd 10.20.14 https://argoproj.github.io/argo-helm \
                argocd argocd-values.yaml & pids+=($!)
        fi
        for pid in "${pids[@]}"; do wait "$pid"; done
        # O k3s instala a Gateway API por conta própria, em segundo plano.
        kubectl wait --for=create crd/gateways.gateway.networking.k8s.io --timeout 5m
        kubectl wait --for=condition=Established crd/gateways.gateway.networking.k8s.io --timeout 1m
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
