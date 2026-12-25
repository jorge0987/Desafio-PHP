"""Lê o chart renderizado e escreve os casos do "promtool test rules"."""
import json
import sys

import yaml

docs = [d for d in yaml.safe_load_all(sys.stdin) if d]
rules = next(d for d in docs if d["kind"] == "PrometheusRule")["spec"]
query = next(d for d in docs if d["kind"] == "AnalysisTemplate")["spec"]["metrics"][0]["provider"]["prometheus"]["query"]


def requests(service, code):
    name = f"websecure-ns-rota-svc-desafio-php-{service}-80@kubernetesgateway"
    return f'traefik_service_requests_total{{service="{name}",code="{code}"}}'


def analysis(name, series, expected):
    """Taxa de sucesso vista pela análise da entrega. Lista vazia é "sem medida"."""
    return {
        "name": name,
        "interval": "10s",
        "input_series": [{"series": s, "values": v} for s, v in series],
        "promql_expr_test": [{
            "expr": query,
            "eval_time": "3m",
            "exp_samples": [{"labels": "{}", "value": v} for v in expected],
        }],
    }


def alert(name, series, alertname, at, fires, labels=None):
    group = next(r for g in rules["groups"] for r in g["rules"] if r.get("alert") == alertname)
    found = {
        "exp_labels": {**group["labels"], **(labels or {})},
        "exp_annotations": {
            k: v.replace("{{ $labels.pod }}", (labels or {}).get("pod", "")) for k, v in group["annotations"].items()
        },
    }
    return {
        "name": name,
        "interval": "1m",
        "input_series": [{"series": s, "values": v} for s, v in series],
        "alert_rule_test": [{"eval_time": at, "alertname": alertname, "exp_alerts": [found] if fires else []}],
    }


up, flat, fail = "0+10x60", "100x60", "0+10x60"
canary, stable = "desafio-canary", "desafio"
rollout = 'rollout_info{name="desafio",namespace="desafio-php",phase="%s"}'
rollout_exported = 'rollout_info{name="desafio",namespace="argo-rollouts",exported_namespace="desafio-php",phase="%s"}'
queue = 'phpfpm_listen_queue{namespace="desafio-php",pod="desafio-abc"}'
slo = {"release": "desafio"}

tests = [
    analysis("versão nova toda boa", [(requests(canary, 200), up)], [1]),
    analysis("versão nova falha em tudo", [(requests(canary, 500), fail)], [0]),
    analysis("metade falha", [(requests(canary, 200), up), (requests(canary, 503), fail)], [0.5]),
    analysis("sem tráfego na versão nova", [(requests(stable, 200), up)], []),
    analysis("erro só na versão antiga não conta", [(requests(stable, 500), fail), (requests(canary, 200), up)], [1]),
    alert("5% de erro queima a margem", [(requests(stable, 200), "0+950x120"), (requests(stable, 500), "0+50x120")],
          "DesafioPhpErrosAltos", "90m", True, slo),
    alert("0,05% de erro cabe na margem", [(requests(stable, 200), "0+9995x120"), (requests(stable, 500), "0+5x120")],
          "DesafioPhpErrosAltos", "90m", False),
    alert("1% de erro por horas", [(requests(stable, 200), "0+990x500"), (requests(stable, 500), "0+10x500")],
          "DesafioPhpErrosPersistentes", "7h", True, slo),
    alert("fila curta não avisa", [(queue, "0 5 0 0 0 0")], "DesafioPhpFila", "4m", False),
    alert("fila longa avisa", [(queue, "5x20")], "DesafioPhpFila", "10m", True, {"pod": "desafio-abc"}),
    alert("sem métricas", [("outra", "1x20")], "DesafioPhpSemMetricas", "10m", True, {"namespace": "desafio-php"}),
    alert("entrega revertida", [(rollout % "Degraded", "1x30")], "DesafioPhpEntregaParada", "15m", True),
    alert("entrega revertida, via ServiceMonitor", [(rollout_exported % "Paused", "1x30")],
          "DesafioPhpEntregaParada", "15m", True),
    alert("entrega terminada", [(rollout % "Healthy", "1x30")], "DesafioPhpEntregaParada", "15m", False),
]

target = sys.argv[1]
with open(f"{target}/rules.yaml", "w", encoding="utf-8") as out:
    yaml.safe_dump(rules, out, allow_unicode=True)
with open(f"{target}/cases.yaml", "w", encoding="utf-8") as out:
    # JSON é YAML válido.
    json.dump({"rule_files": ["rules.yaml"], "evaluation_interval": "1m", "tests": tests}, out, ensure_ascii=False)
