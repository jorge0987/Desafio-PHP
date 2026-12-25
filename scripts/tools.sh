#!/usr/bin/env bash
# Baixa as ferramentas em .bin/, com versão fixa e SHA-256 conferido. Linux amd64.
# Uso: scripts/tools.sh [ferramenta ...]   Depois: export PATH="$PWD/.bin:$PATH"
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .bin

GH=https://github.com
get() { # nome sha256 url caminho_no_pacote
    local tmp; tmp=$(mktemp -d)
    curl -fsSL --retry 3 -o "$tmp/file" "$3"
    echo "$2  $tmp/file" | sha256sum --check --quiet
    case "$3" in
        *.tar.gz) tar xzf "$tmp/file" -C "$tmp" "$4"; install -m 755 "$tmp/$4" ".bin/$1" ;;
        *.zip) unzip -qo "$tmp/file" "$4" -d "$tmp"; install -m 755 "$tmp/$4" ".bin/$1" ;;
        *) install -m 755 "$tmp/file" ".bin/$1" ;;
    esac
    rm -rf "$tmp"
    echo "$1 pronto"
}

[ $# -gt 0 ] || set -- actionlint helm k3d k6 kubeconform kubectl shellcheck terraform
for tool in "$@"; do
    case "$tool" in
        actionlint) get actionlint 8aca8db96f1b94770f1b0d72b6dddcb1ebb8123cb3712530b08cc387b349a3d8 "$GH/rhysd/actionlint/releases/download/v1.7.12/actionlint_1.7.12_linux_amd64.tar.gz" actionlint ;;
        helm) get helm 6cdf79e68da335e67f615c89c9ff090ff4733dbfef5ee8fd5f93ffbdd7460656 https://get.helm.sh/helm-v4.3.3-linux-amd64.tar.gz linux-amd64/helm ;;
        k3d) get k3d 06d8f25bc3a971c4eb29e0ff08429b180402db0f4dec838c9eac427e296800a0 "$GH/k3d-io/k3d/releases/download/v5.9.0/k3d-linux-amd64" ;;
        k6) get k6 5a5ecf23529ccf93135bc7e5b0c1cd5126ecf5f2672e22eed1556a0ab74abb87 "$GH/grafana/k6/releases/download/v2.4.0/k6-v2.4.0-linux-amd64.tar.gz" k6-v2.4.0-linux-amd64/k6 ;;
        kubeconform) get kubeconform 9bc2bffbf71f261128533edaf912153948b7ff238f9a531ae6d34466ec287883 "$GH/yannh/kubeconform/releases/download/v0.8.0/kubeconform-linux-amd64.tar.gz" kubeconform ;;
        kubectl) get kubectl 6129359f4e1f3848a5572ccb0b26cf28b8ca08cef38c95a765b2f64a2c961a2f https://dl.k8s.io/release/v1.37.0/bin/linux/amd64/kubectl ;;
        shellcheck) get shellcheck b7af85e41cc99489dcc21d66c6d5f3685138f06d34651e6d34b42ec6d54fe6f6 "$GH/koalaman/shellcheck/releases/download/v0.11.0/shellcheck-v0.11.0.linux.x86_64.tar.gz" shellcheck-v0.11.0/shellcheck ;;
        terraform) get terraform c020da3e2b9e6ab1484119034bfe4233aa2b1669fc10e2455edded020ccd0510 https://releases.hashicorp.com/terraform/1.17.3/terraform_1.17.3_linux_amd64.zip terraform ;;
        *) echo "ferramenta desconhecida: $tool" >&2; exit 1 ;;
    esac
done
