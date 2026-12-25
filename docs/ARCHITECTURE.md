# Arquitetura

O cluster EKS descrito aqui nunca rodou na AWS. Esta página separa o que roda, em contêiner e em cluster local, do que está só escrito.

## Serviço, que roda em contêiner

```text
cliente -> nginx :8080 -> PHP-FPM 127.0.0.1:9000 -> public/index.php
```

- nginx e PHP-FPM ficam na mesma imagem, com o usuário `appuser` (UID 1001).
- `app/docker/k8s/start.sh` inicia o PHP-FPM, confere a porta 9000 e deixa o nginx em primeiro plano.
- `/ping` e `/status` são respondidos pelo PHP-FPM, sem executar código da aplicação.
- As outras rotas são respondidas pelo `index.php`: `/`, `/info`, `/health`, `/ready`, `/metrics` e `/stress`.
- Com o PHP parado, o nginx devolve 502. O `/stress` ocupa CPU de propósito, por até 5 segundos, e não deve ficar aberto na internet.
- Não há banco de dados nem Redis neste repositório.

## Notas de PHP-FPM

- A imagem usa `pm = dynamic` com até 20 processos (`app/docker/k8s/php-fpm.conf`). O chart troca esse arquivo por outro, com até 50 (`helm/laravel-app/values.yaml`).
- Para dimensionar `pm.max_children`: (memória do contêiner - memória dos outros processos) / memória média por processo. É preciso medir com carga; os valores atuais não foram calibrados.
- Quando todos os processos estão ocupados, os pedidos esperam em fila. Em `/status`, veja `listen queue` e `max children reached`.
- `opcache.validate_timestamps = 0`: mudança em arquivo PHP só vale depois de reiniciar o contêiner.
- Pedidos com mais de 10 segundos vão para o log lento; com mais de 30, são encerrados.

## Checagem de saúde

| Probe | O que faz | Quando falha |
|---|---|---|
| Readiness | `GET /ready`, respondido pelo `index.php`, com limite de 10s | PHP parado, travado ou com erro fatal. O pod sai do Service |
| Liveness | `nc -z 127.0.0.1 9000` | PHP-FPM encerrado. O contêiner reinicia |

- A liveness não usa um processo do PHP. Por isso, um pico de carga não reinicia pods.
- O limite de 10s da readiness tolera fila. PHP parado falha na hora, sem esperar o limite.
- Se todos os pods ficarem saturados por mais de cerca de 30s, todos podem sair do Service ao mesmo tempo.
- As probes não aparecem no log do PHP-FPM.

## Desenho para a AWS

Definido em `terraform/`, com os valores de `terraform.tfvars`:

| Item | Configuração |
|---|---|
| Rede | VPC em 3 zonas, sub-redes públicas e privadas, 1 NAT Gateway |
| Cluster | EKS 1.30, com segredos cifrados por KMS |
| Nós | Grupo gerenciado `t4g.medium` (ARM64), spot, de 1 a 4 nós |
| Imagens | 4 repositórios ECR, com verificação no envio |
| IAM | Papéis para contas de serviço de componentes do cluster |

Escolhas que cortam custo e reduzem disponibilidade:

- Um único NAT Gateway: se a zona dele cair, os nós das outras perdem a saída para a internet.
- Nós spot: a AWS pode retirá-los com aviso curto.

Pontos em aberto: a API do cluster aceita qualquer origem (`0.0.0.0/0`), a versão 1.30 saiu de suporte, o metrics-server não é instalado e não há autoscaler de nós.

## Chart

O chart `helm/laravel-app` gera ConfigMap, Service, Deployment, HPA e ServiceAccount, no namespace do release. O registro da imagem vem de `global.imageRegistry`, e a tag é obrigatória (`image.tag`).

- Service do tipo LoadBalancer, em HTTP. O Ingress está desligado e não há TLS.
- HPA de 2 a 10 pods, por CPU (70%) e memória (80%). Precisa do metrics-server.
- Contêiner sem root, sem escalada de privilégio e sem capacidades do Linux.
- Não há NetworkPolicy, PodDisruptionBudget nem gestão de segredos.
