# Desafio-PHP

Projeto de estudo: um serviço PHP pequeno, empacotado em contêiner, com chart Helm e o desenho de um cluster EKS em Terraform.

**O cluster EKS descrito aqui nunca rodou na AWS.** Não há ambiente no ar. O Terraform passa em `terraform validate`; isso confere a sintaxe e os tipos, não prova que a infraestrutura sobe.

## O que existe

| Parte | Onde | Situação |
|---|---|---|
| Serviço PHP | `app/src/public/index.php` | Roda em contêiner. É PHP puro, sem framework |
| Imagem nginx + PHP-FPM | `app/Dockerfile.k8s` | Constrói e roda sem usuário root |
| Chart Helm | `helm/laravel-app` | Gera os manifestos; ainda não sobe sozinho (veja abaixo) |
| VPC, EKS, ECR e IAM | `terraform/` | Validado, nunca aplicado em um cluster real |
| Workflows | `.github/workflows` | Escritos; o caminho até a AWS nunca foi exercitado |
| Testes de carga k6 | `benchmarks/k6-scripts` | Rascunhos, sem resultado publicado |

O desenho está em [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Como rodar

Precisa de Docker. A partir da raiz do repositório:

```bash
docker build -f app/Dockerfile.k8s -t desafio-php app
docker run --rm -p 8080:8080 desafio-php
```

Em outro terminal:

```bash
curl http://localhost:8080/        # JSON com a versão do PHP e as rotas
curl http://localhost:8080/ping    # "pong", respondido pelo PHP-FPM
curl http://localhost:8080/status  # processos e fila do PHP-FPM
```

Para conferir o chart e o Terraform sem conta na AWS:

```bash
helm lint helm/laravel-app
helm template laravel-app helm/laravel-app

cd terraform
terraform init -backend=false
terraform validate
```

## O que não funciona ainda

- **Laravel e Swoole:** o `composer.json` pede os pacotes, mas a aplicação não os carrega. As rotas e os controllers em `app/src/app` e `app/src/routes` não são usados, e `app/Dockerfile.swoole` está vazio.
- **Checagem de saúde:** `/health` e `/ready` são respondidos pelo nginx e não percebem falha do PHP.
- **Métricas:** `/metrics` devolve um valor que o Prometheus não aceita. Não há painel nem alerta.
- **Chart:** o Deployment usa a conta de serviço `laravel-app-sa`, que o chart não cria. A imagem padrão aponta para um registro privado.
- **`docker compose`:** depende do `Dockerfile.swoole` vazio e de pastas que não existem no código.
- **Testes:** não há teste automatizado da aplicação, e as falhas de qualidade não reprovam o CI.
- **Entrega:** os jobs de produção e de `terraform apply` não são alcançados pelas condições dos workflows. Veja [docs/CICD.md](docs/CICD.md).
- **Terraform:** sem estado remoto ativo, e com EKS 1.30, versão que já saiu de suporte.

## Próximos passos

1. Fazer a checagem de saúde passar pelo PHP e corrigir o `/metrics`.
2. Criar testes das rotas e fazer o CI reprovar quando falharem.
3. Subir o chart em um cluster local, com teste de carga, queda de pod e volta de versão.
4. Medir disponibilidade e latência, com SLO, alerta e runbook.
5. Ativar estado remoto com trava, atualizar versões e trocar a chave da AWS por OIDC.
6. Só então criar o cluster na AWS, com limite de gasto e destruição testada.

## Documentação

- [Arquitetura](docs/ARCHITECTURE.md)
- [Implantação](docs/DEPLOYMENT.md)
- [CI/CD](docs/CICD.md)
- [Testes](docs/TESTING.md)
- [Acesso do GitHub à AWS](docs/IAM-SETUP.md)
- [Configuração do GitHub](docs/GITHUB-SETUP.md)
