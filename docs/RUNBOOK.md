# Runbook

Os exemplos usam o release `desafio` no namespace `desafio-php`. O comando `kubectl argo rollouts` vem do plugin do Argo Rollouts.

## Voltar a versão

Uma entrega ruim é cancelada sozinha: o tráfego volta para a versão anterior e o rollout fica `Degraded`. Para cancelar antes:

```bash
kubectl argo rollouts abort desafio -n desafio-php
```

Depois, reverta o commit que mudou `deploy/argocd/values.yaml`. Enquanto ele estiver na `main`, o Argo CD continua pedindo a versão ruim.

## Entrega parada

Alerta `DesafioPhpEntregaParada`: a última entrega não terminou no tempo normal. Veja o motivo com `kubectl argo rollouts get rollout desafio -n desafio-php`.

- **`Degraded`:** a entrega foi revertida e a versão anterior atende tudo. Corrija ou reverta o commit.
- **`Paused`, com análise `Inconclusive`:** a versão nova não recebeu tráfego que desse para medir. Se ela estiver boa, continue com `kubectl argo rollouts promote desafio -n desafio-php`. Se não, use `abort`.

## Erros altos

Alertas `DesafioPhpErrosAltos` e `DesafioPhpErrosPersistentes`.

1. Há uma entrega em andamento? `kubectl argo rollouts get rollout desafio -n desafio-php`. Se houver, cancele.
2. Quais respostas falham? `kubectl logs -n desafio-php -l app.kubernetes.io/instance=desafio -c nginx --tail=200 | grep '"status":5'`
3. **502** é PHP fora do ar: veja `kubectl logs ... -c php --previous`. **504** é PHP lento: siga [Fila no PHP](#fila-no-php).

## Fila no PHP

Alerta `DesafioPhpFila`: todos os processos do PHP estão ocupados.

1. O HPA chegou ao máximo? `kubectl get hpa -n desafio-php`. Se sim, aumente `autoscaling.maxReplicas`.
2. A CPU está baixa? Então os pedidos esperam por algo que não é CPU. Aumentar `php.maxChildren` ajuda, mas suba junto o limite de memória: 32 MiB por processo.

## Sem métricas

Alerta `DesafioPhpSemMetricas`: nenhum pod entrega métricas.

1. Há pods prontos? `kubectl get pods -n desafio-php`
2. Se há, o Prometheus alcança a porta 8081? Confira `networkPolicy.monitoringNamespace`.
