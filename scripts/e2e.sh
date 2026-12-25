#!/usr/bin/env bash
# Bateria ponta a ponta no cluster de scripts/cluster.sh.
# Uso: scripts/e2e.sh [teste ...]   Sem argumento, roda todos, na ordem.
# Precisa de docker, k3d, kubectl, helm e k6.
# shellcheck disable=SC2317,SC2329 # os testes são chamados pelo nome
set -euo pipefail
cd "$(dirname "$0")/.."

CLUSTER=${CLUSTER:-desafio-php}
export KUBECONFIG=$PWD/.kube/$CLUSTER
URL=http://127.0.0.1:${HTTP_PORT:-8088}
NS=desafio-php
APP=desafio
OUT=$(mktemp -d)
trap 'kill $(jobs -p) 2>/dev/null || true; rm -rf "$OUT"' EXIT

ALL=(instala rotas isolamento metricas entrega_boa entrega_com_erro entrega_quebrada pod_apagado php_encerrado no_drenado escala alerta gitops)

log() { echo "   $*"; }
fail() { echo "   FALHOU: $*" >&2; return 1; }

deploy() { # imagem [opções do helm]
    local tag=$1; shift
    # O Argo Rollouts também muda o Service e o HTTPRoute. Com --server-side, o Helm
    # recusaria a atualização por conflito de dono.
    helm upgrade --install "$APP" helm/desafio-php --server-side=false --namespace "$NS" \
        --values deploy/local/values.yaml --set image.tag="$tag" "$@" > /dev/null
}

ready_pod() { # um pod pronto que não está saindo
    # shellcheck disable=SC2016 # é modelo do kubectl
    kubectl -n "$NS" get pod -l app.kubernetes.io/instance="$APP" -o go-template='{{range .items}}{{if not .metadata.deletionTimestamp}}{{$n := .metadata.name}}{{range .status.conditions}}{{if and (eq .type "Ready") (eq .status "True")}}{{$n}}{{"\n"}}{{end}}{{end}}{{end}}{{end}}' | head -1
}

phase() { kubectl -n "$NS" get rollout "$APP" -o jsonpath='{.status.phase}'; }
weight() { kubectl -n "$NS" get httproute "$APP" -o jsonpath='{.spec.rules[0].backendRefs[1].weight}'; }
served() { curl -fs -m 5 "$URL/" | grep -o '"version":"[^"]*"' | cut -d'"' -f4; }

wait_phase() { # fase segundos
    local i
    for ((i = 0; i < $2; i += 2)); do
        # O controlador precisa ter visto a última mudança antes de a fase valer.
        if [ "$(kubectl -n "$NS" get rollout "$APP" -o jsonpath='{.metadata.generation}')" = \
             "$(kubectl -n "$NS" get rollout "$APP" -o jsonpath='{.status.observedGeneration}')" ] \
            && [ "$(kubectl -n "$NS" get deploy "$APP" -o jsonpath='{.metadata.generation}')" = \
                 "$(kubectl -n "$NS" get rollout "$APP" -o jsonpath='{.status.workloadObservedGeneration}')" ] \
            && [ "$(phase)" = "$1" ]; then
            return 0
        fi
        sleep 2
    done
    kubectl -n "$NS" get rollout,pods
    kubectl -n "$NS" get rollout "$APP" -o jsonpath='{range .status.conditions[*]}{.type}={.status} {.reason} {.lastUpdateTime}: {.message}{"\n"}{end}'
    fail "o rollout não chegou a $1 em $2s (está em $(phase))"
}

load() { # nome duração erro_máximo [opções do k6]
    local name=$1 duration=$2 max=$3; shift 3
    # exec: assim o pid devolvido é o do k6, e encerrar o teste encerra a carga.
    exec k6 run --quiet -e BASE_URL="$URL" -e DURATION="$duration" -e MAX_ERROR_RATE="$max" "$@" \
        tests/k6/load.js > "$OUT/$name" 2> "$OUT/$name.err"
}

result() { # nome pid
    local status=0
    wait "$2" || status=$?
    log "$(cat "$OUT/$1")"
    [ "$status" -eq 0 ] || { grep -i threshold "$OUT/$1.err" || true; fail "a carga passou do limite de erro ou de tempo"; }
}

prometheus() { # consulta
    kubectl -n monitoring exec prometheus-monitoring-kube-prometheus-prometheus-0 -c prometheus -- \
        promtool query instant http://localhost:9090 "$1"
}

base() { # imagem: parte de uma versão saudável, sem passar pela entrega progressiva
    if [ "$(phase 2>/dev/null)" = Healthy ] && [ "$(served)" = "$1" ]; then return 0; fi
    if helm status "$APP" --namespace "$NS" > /dev/null 2>&1; then
        helm uninstall "$APP" --namespace "$NS" --wait > /dev/null
        kubectl -n "$NS" wait --for=delete pod -l app.kubernetes.io/instance="$APP" --timeout=120s > /dev/null
    fi
    deploy "$1"
    wait_phase Healthy 180
    serves "$1"
}

alert() { # nome segundos: espera o alerta disparar
    local i
    for ((i = 0; i < $2; i += 3)); do
        prometheus "ALERTS{alertname=\"$1\",alertstate=\"firing\"}" | grep -q firing && return 0
        sleep 3
    done
    fail "o alerta $1 não disparou"
}

serves() { # versão: espera o serviço responder com ela
    local i
    for ((i = 0; i < 60; i += 2)); do [ "$(served)" = "$1" ] && return 0; sleep 2; done
    fail "o serviço não respondeu com a versão $1"
}

images() {
    docker build -q -t desafio-php:v1 --build-arg VERSION=v1 app > /dev/null
    docker build -q -t desafio-php:v2 --build-arg VERSION=v2 app > /dev/null
    docker build -q -t desafio-php:erro --target erro --build-arg BASE=desafio-php:v1 tests/imagens > /dev/null
    docker build -q -t desafio-php:quebrada --target quebrada --build-arg BASE=desafio-php:v1 tests/imagens > /dev/null
    k3d image import -c "$CLUSTER" desafio-php:v1 desafio-php:v2 desafio-php:erro desafio-php:quebrada > /dev/null
}

instala() { # sobe em um namespace que exige o nível "restricted"
    images
    kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f - > /dev/null
    kubectl label namespace "$NS" pod-security.kubernetes.io/enforce=restricted --overwrite > /dev/null
    deploy v1
    wait_phase Healthy 180
    serves v1
}

rotas() {
    k6 run --quiet --summary-mode=disabled -e BASE_URL="$URL" tests/k6/smoke.js
}

isolamento() { # a política de rede separa o serviço do resto do cluster
    local ip
    ip=$(kubectl -n "$NS" get pod -l app.kubernetes.io/instance="$APP" -o jsonpath='{.items[0].status.podIP}')
    local probe="for p in 8080 8081; do nc -z -w 3 $ip \$p && echo aberta; done; nc -z -w 3 kubernetes.default 443 && echo controle"
    local seen
    seen=$(kubectl run "sonda-$RANDOM" -n default --rm -i --quiet --restart=Never --image=rancher/mirrored-library-busybox:1.37.0 \
        --command -- sh -c "$probe; true")
    [ "$seen" = controle ] || fail "outro namespace alcançou o serviço: $seen"
    local pod
    pod=pod/$(ready_pod)
    # shellcheck disable=SC2016 # é código PHP
    kubectl -n "$NS" exec "$pod" -c php -- php -r \
        'exit(@stream_socket_client("tcp://" . getenv("KUBERNETES_SERVICE_HOST") . ":443", $e, $m, 3) === false && @stream_socket_client("tcp://1.1.1.1:443", $e, $m, 3) === false ? 0 : 1);' \
        || fail "o serviço conseguiu abrir conexão para fora"
    kubectl -n "$NS" exec "$pod" -c php -- sh -c '! touch /app/x 2>/dev/null' || fail "o disco da imagem aceita escrita"
}

metricas() {
    for _ in $(seq 30); do
        if prometheus "phpfpm_up{namespace=\"$NS\"}" | grep -q phpfpm_up \
            && prometheus "traefik_service_requests_total{service=~\".+-svc-$NS-$APP-.+\"}" | grep -q service; then
            return 0
        fi
        sleep 3
    done
    prometheus 'up' || true
    prometheus 'count by (service) (traefik_service_requests_total)' || true
    fail "o Prometheus não tem as métricas do serviço"
}

entrega_boa() { # v1 -> v2 sob carga, sem perder pedido
    base v1
    load boa 150s 0 & local pid=$!
    sleep 5; deploy v2
    local seen=0
    for _ in $(seq 60); do [ "$(weight)" -gt 0 ] && seen=1 && break; sleep 1; done
    [ "$seen" = 1 ] || fail "a versão nova nunca recebeu parte do tráfego"
    log "versão nova com $(weight)% do tráfego"
    wait_phase Healthy 240
    result boa $pid
    [ "$(served)" = v2 ] || fail "a v2 não assumiu"
}

entrega_com_erro() { # as probes passam, mas os pedidos falham: a análise tem de reverter sozinha
    base v2
    load erro 120s 0.25 & local pid=$!
    sleep 5; deploy erro
    wait_phase Degraded 180
    log "revertida: $(kubectl -n "$NS" get rollout "$APP" -o jsonpath='{.status.message}' | head -c 160)"
    [ "$(weight)" = 0 ] || fail "a versão com erro ainda recebe tráfego"
    result erro $pid
    for _ in $(seq 20); do [ "$(served)" = v2 ] || fail "a versão com erro ainda responde"; done
    deploy v2; wait_phase Healthy 240
}

entrega_quebrada() { # erro de sintaxe: nunca fica pronta, nunca recebe tráfego, e alguém é avisado
    base v2
    load quebrada 90s 0 & local pid=$!
    sleep 5; deploy quebrada --set canary.progressDeadlineSeconds=60
    wait_phase Degraded 180
    result quebrada $pid
    alert DesafioPhpEntregaParada 150
    deploy v2; wait_phase Healthy 240
}

pod_apagado() {
    load pod 40s 0 & local pid=$!
    sleep 5
    kubectl -n "$NS" delete pod "$(ready_pod)" --wait=false > /dev/null
    result pod $pid
    wait_phase Healthy 120
}

php_encerrado() { # o PHP de um pod cai sem aviso; o pod tem de sair e voltar sozinho
    local pod before
    pod=pod/$(ready_pod)
    before=$(kubectl -n "$NS" get "$pod" -o jsonpath='{.status.containerStatuses[?(@.name=="php")].restartCount}')
    load php 40s 0.05 & local pid=$!
    sleep 5
    kubectl -n "$NS" exec "$pod" -c php -- sh -c 'kill -TERM 1'
    result php $pid
    kubectl -n "$NS" wait --for=condition=Ready "$pod" --timeout=60s > /dev/null
    [ "$(kubectl -n "$NS" get "$pod" -o jsonpath='{.status.containerStatuses[?(@.name=="php")].restartCount}')" -gt "$before" ] \
        || fail "o contêiner do PHP não reiniciou"
}

no_drenado() { # manutenção do nó: o PDB e o desligamento gradual seguram o tráfego
    local node=k3d-$CLUSTER-agent-0
    load no 90s 0 & local pid=$!
    sleep 5
    kubectl drain "$node" --ignore-daemonsets --delete-emptydir-data --timeout=80s \
        --pod-selector="app.kubernetes.io/instance=$APP" > /dev/null 2>&1 || { kubectl uncordon "$node"; fail "o nó não esvaziou"; }
    [ -z "$(kubectl -n "$NS" get pod -l app.kubernetes.io/instance="$APP" --field-selector spec.nodeName="$node" -o name)" ] \
        || fail "sobrou pod no nó"
    kubectl uncordon "$node" > /dev/null
    result no $pid
}

escala() { # CPU alta cria pods
    local before after
    before=$(kubectl -n "$NS" get rollout "$APP" -o jsonpath='{.spec.replicas}')
    load escala 120s 0.01 -e TARGET='/stress?ms=50' -e RATE=30 -e MAX_P95_MS=5000 & local pid=$!
    for _ in $(seq 55); do
        after=$(kubectl -n "$NS" get rollout "$APP" -o jsonpath='{.status.readyReplicas}')
        [ "$after" -gt "$before" ] && break
        sleep 2
    done
    result escala $pid
    [ "$after" -gt "$before" ] || fail "continuou com $before pods"
    log "de $before para $after pods"
}

alerta() { # fila no PHP dispara o alerta, sem tirar pod do ar
    local pods
    wait_phase Healthy 60
    mapfile -t pods < <(kubectl -n "$NS" get pod -l app.kubernetes.io/instance="$APP" -o name)
    load alerta 200s 1 -e TARGET='/stress?ms=5000' -e RATE=20 -e MAX_P95_MS=60000 & local pid=$!
    alert DesafioPhpFila 190
    kubectl -n "$NS" wait --for=condition=Ready "${pods[@]}" --timeout=1s > /dev/null || fail "a carga tirou pod do ar"
    kill $pid
    wait $pid 2>/dev/null || true
    wait_phase Healthy 120
}

gitops() { # o Argo CD instala a partir do GitHub, entrega uma versão e desfaz mudança manual
    local revision=${GIT_REVISION:-$(git rev-parse HEAD)}
    app() { kubectl -n argocd get application desafio-php -o jsonpath="$1"; }
    synced() { # segundos
        local i
        for ((i = 0; i < $1; i += 3)); do
            [ "$(app '{.status.sync.status}/{.status.health.status}')" = Synced/Healthy ] && return 0
            sleep 3
        done
        app '{range .status.resources[?(@.status!="Synced")]}{.kind}/{.name} {.status}{"\n"}{end}'
        kubectl -n "$NS" get httproute "$APP" -o yaml --show-managed-fields
        fail "o Argo CD não chegou a Synced/Healthy"
    }
    release() { # imagem: troca só a revisão e os valores do arquivo de produção
        kubectl patch --local -f deploy/argocd/application.yaml --type merge -o yaml -p "{\"spec\":{\"source\":{
            \"targetRevision\":\"$revision\",\"helm\":{\"valueFiles\":[\"../../deploy/local/values.yaml\"],
            \"parameters\":[{\"name\":\"image.tag\",\"value\":\"$1\"}]}}}}" | kubectl apply -f - > /dev/null
    }

    helm uninstall "$APP" --namespace "$NS" --wait > /dev/null
    kubectl -n "$NS" wait --for=delete pod -l app.kubernetes.io/instance="$APP" --timeout=120s > /dev/null
    release v1
    synced 180
    serves v1

    load gitops 170s 0 & local pid=$!
    sleep 5; release v2
    local top=0 now
    for _ in $(seq 150); do
        now=$(weight); [ "$now" -gt "$top" ] && top=$now
        [ "$(served)" = v2 ] && [ "$(phase)" = Healthy ] && [ "$now" = 0 ] && [ "$top" -gt 0 ] && break
        sleep 1
    done
    [ "$top" -ge 50 ] || fail "o Argo CD atropelou a divisão de tráfego (máximo de $top%)"
    result gitops $pid
    synced 60
    [ "$(served)" = v2 ] || fail "a v2 não assumiu"

    kubectl -n "$NS" delete pdb "$APP" > /dev/null
    for _ in $(seq 30); do kubectl -n "$NS" get pdb "$APP" > /dev/null 2>&1 && return 0; sleep 2; done
    fail "o Argo CD não recriou o recurso apagado à mão"
}

[ $# -gt 0 ] || set -- "${ALL[@]}"
failed=()
for name in "$@"; do
    echo "== $name"
    start=$SECONDS
    # Em um processo separado, para o "set -e" valer dentro do teste.
    status=0
    if [[ " ${ALL[*]} " != *" $name "* ]]; then echo "teste desconhecido: $name" >&2; exit 1; fi
    # A carga de fundo termina junto com o teste.
    set +e; (trap 'kill $(jobs -p) 2>/dev/null || true' EXIT; set -e; "$name"); status=$?; set -e
    if [ $status -eq 0 ]; then
        echo "   ok ($((SECONDS - start))s)"
    else
        failed+=("$name")
        # Volta a uma versão boa, para uma falha não derrubar os testes seguintes.
        [ "$name" = instala ] || [ "$name" = gitops ] || (base v2) || true
    fi
    # Sem instalação, os outros testes só repetiriam o mesmo erro.
    if [ "$name" = instala ] && [ $status -ne 0 ]; then break; fi
done

echo
if [ ${#failed[@]} -gt 0 ]; then echo "Falharam: ${failed[*]}"; exit 1; fi
echo "Todos passaram."
