# Testes

## Em cada PR

O workflow `CI` roda tudo abaixo e não usa a AWS.

| Job | O que reprova |
|---|---|
| PHP | Teste de rota, PHPStan nível 8, PHPCS ou pacote com falha conhecida |
| Chart e workflows | Manifesto fora do esquema, valor perigoso aceito, configuração insegura, ou consulta de alerta e de entrega com resultado errado (dados simulados) |
| Terraform | Plano com erro ou regra de segurança quebrada, com a AWS simulada |
| Imagem | Rota que não responde, métrica que some com o PHP ocupado, desligamento que corta pedido, ou vulnerabilidade alta ou crítica com correção disponível, em amd64 e arm64 |
| Cluster | Qualquer teste da bateria. São três clusters ao mesmo tempo, cada um com uma parte |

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
| `entrega_quebrada` | Erro de sintaxe nunca recebe tráfego, com zero erro. A entrega é cancelada no prazo, mesmo logo depois de outra reversão, e o alerta de entrega parada dispara |
| `pod_apagado` | Apagar um pod não causa erro |
| `php_encerrado` | O PHP de um pod cai; o contêiner reinicia sozinho, com até 5% de erro no período |
| `no_drenado` | Esvaziar um nó não causa erro |
| `escala` | CPU alta cria pods |
| `alerta` | Fila no PHP dispara o alerta, e nenhum pod sai do ar por causa da carga |
| `gitops` | O Argo CD instala do GitHub, entrega uma versão aos poucos com zero erro e recria um recurso apagado à mão |

As versões com defeito estão em `tests/imagens/Dockerfile`.

## O que esta bateria não prova

- Nada da AWS: Auto Mode, balanceador, IAM, latência entre zonas.
- Desempenho máximo. Não há número publicado; a máquina do CI varia.
