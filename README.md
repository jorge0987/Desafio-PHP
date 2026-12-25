# Desafio-PHP

Projeto de estudo: um serviço PHP pequeno, com uma implantação cloud native testada de ponta a ponta em cluster local.

> **Não há ambiente na AWS.** O Terraform está escrito e testado com um provedor simulado, mas não foi aplicado a partir desta versão.

## O que tem aqui

| Parte | Onde | Como é conferida |
|---|---|---|
| Serviço PHP 8.5, sem framework | `app/` | Testes de rota, PHPStan e PHPCS |
| Imagem sem root, amd64 e arm64 | `app/Dockerfile` | Construída, testada e verificada pelo Trivy nas duas arquiteturas |
| Chart Helm | `helm/desafio-php` | Esquema do Kubernetes e instalação em cluster |
| Entrega progressiva (Argo Rollouts) | `helm/desafio-php/templates/rollout.yaml` | Versão boa, versão com erro e versão quebrada, sob carga |
| Métricas, SLO e alertas | `helm/desafio-php/templates/monitoring.yaml` | Coleta e disparo de alerta em cluster |
| GitOps (Argo CD) | `deploy/argocd` | Instala do GitHub, entrega versão e desfaz mudança manual em cluster |
| EKS 1.37 em Terraform | `terraform/` | `terraform test`, sem conta na AWS |

## Rodar

Só o serviço, com Docker:

```bash
docker compose -f app/docker-compose.yml up --build
curl http://localhost:8080/          # versão, PHP e pod
curl http://localhost:8081/metrics   # porta interna: métricas do PHP-FPM
```

O cluster completo, com Gateway, Prometheus e Argo Rollouts (Linux, cerca de 4 GB de memória):

```bash
scripts/tools.sh                     # ferramentas em .bin/, com SHA-256 conferido
export PATH="$PWD/.bin:$PATH"
scripts/cluster.sh up
scripts/e2e.sh                       # a bateria descrita em docs/TESTING.md
scripts/cluster.sh down
```

## Publicar uma versão

1. Crie a tag `vX.Y.Z`. O workflow **Release** repete todos os testes, publica a imagem e o chart no GitHub Container Registry e assina a imagem.
2. Na primeira vez, torne públicos os pacotes `desafio-php` e `charts/desafio-php` na sua conta do GitHub. Eles nascem privados, e o cluster não tem senha para baixá-los.
3. Ponha a versão e o digest em `deploy/argocd/values.yaml`, por PR. O Argo CD aplica, e a versão nova recebe 5%, 25% e 50% do tráfego antes de assumir.

## Falta fazer

- Aplicar na AWS e repetir a bateria lá. O passo a passo está em [docs/AWS.md](docs/AWS.md).
- TLS no Gateway, com certificado e domínio.
- Destino para os alertas. Hoje eles disparam no Prometheus e ninguém é avisado.
- Exigir a assinatura da imagem na entrada do cluster.

## Documentação

- [Arquitetura e escolhas](docs/ARCHITECTURE.md)
- [Testes](docs/TESTING.md)
- [Runbook](docs/RUNBOOK.md)
- [Caminho até a AWS](docs/AWS.md)
