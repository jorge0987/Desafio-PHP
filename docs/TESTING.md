# Testes

## Em cada PR

O workflow `CI` roda tudo abaixo e não usa a AWS.

| Job | O que reprova |
|---|---|
| PHP | Teste de rota, PHPStan nível 8, PHPCS ou pacote com falha conhecida |
| Chart, Terraform e workflows | Manifesto fora do esquema, valor perigoso aceito, plano do Terraform com erro, configuração insegura |
| Imagem | Rota que não responde, métrica que some com o PHP ocupado, desligamento que corta pedido, ou vulnerabilidade alta ou crítica com correção disponível, em amd64 e arm64 |
| Ponta a ponta em cluster | Qualquer teste da bateria |

## Bateria ponta a ponta

`scripts/e2e.sh` roda no cluster de `scripts/cluster.sh`: k3s com dois nós, em zonas diferentes. A carga é de 100 pedidos por segundo, em ritmo fixo. Para rodar um teste só: `scripts/e2e.sh entrega_com_erro`.

| Teste | O que precisa acontecer |
|---|---|
| `instala` | Sobe em um namespace que exige o nível de segurança `restricted` |
| `rotas` | As rotas públicas respondem; as internas não aparecem |
| `isolamento` | Outro namespace não alcança o serviço, o serviço não sai para a rede e o disco não aceita escrita |
| `metricas` | O Prometheus recebe as métricas do serviço e do Gateway |
| `entrega_boa` | A versão nova recebe parte do tráfego e assume, com zero erro |
| `entrega_com_erro` | A versão passa nas probes, mas falha nos pedidos: é retirada sozinha |
| `entrega_quebrada` | Erro de sintaxe nunca recebe tráfego, com zero erro |
| `pod_apagado` | Apagar um pod não causa erro |
| `php_encerrado` | O PHP de um pod cai; o contêiner reinicia sozinho, com até 5% de erro no período |
| `no_drenado` | Esvaziar um nó não causa erro |
| `escala` | CPU alta cria pods |
| `alerta` | Fila no PHP dispara o alerta |
| `gitops` | O Argo CD instala do GitHub, entrega uma versão aos poucos com zero erro e recria um recurso apagado à mão |

As versões com defeito estão em `tests/imagens/Dockerfile`.

## O que esta bateria não prova

- Nada da AWS: Auto Mode, balanceador, IAM, latência entre zonas.
- Desempenho máximo. Não há número publicado; a máquina do CI varia.
