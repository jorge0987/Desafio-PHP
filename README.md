# Desafio-PHP

Projeto de estudo: um serviço PHP pequeno, empacotado em contêiner, com chart Helm e o desenho de um cluster EKS em Terraform.

> **A AWS ainda não está configurada.** O cluster descrito aqui nunca rodou e não há ambiente no ar. PR e push na `main` não usam credencial da AWS. Publicar a imagem e fazer deploy só acontecem por disparo manual, e hoje esses disparos falham.

## O que existe

| Parte | Onde | Situação |
|---|---|---|
| Serviço PHP | `app/src/public/index.php` | PHP puro, sem framework, com testes de rota |
| Imagem nginx + PHP-FPM | `app/Dockerfile.k8s` | Roda sem usuário root, em amd64 e arm64 |
| Chart Helm | `helm/laravel-app` | Testado em cluster local (k3s) |
| VPC, EKS, ECR e IAM | `terraform/` | Passa em `validate`, nunca aplicado |
| Workflows | `.github/workflows` | Conferem cada PR; o caminho até a AWS nunca foi exercitado |
| Testes de carga k6 | `benchmarks/k6-scripts` | O de fumaça roda no CI; não há resultado publicado |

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
curl http://localhost:8080/health  # JSON, respondido pelo PHP
curl http://localhost:8080/metrics # processos e fila do PHP-FPM, no formato do Prometheus
```

Com Prometheus junto, em `http://localhost:9090`:

```bash
docker compose -f app/docker-compose.yml up --build
```

O `app/build-and-test.sh` sobe esse mesmo ambiente, confere as rotas e desliga.

Para conferir o chart e o Terraform sem conta na AWS:

```bash
helm lint helm/laravel-app --set image.tag=teste
helm template laravel-app helm/laravel-app --set image.tag=teste

cd terraform
terraform init -backend=false
terraform validate
```

## O que não funciona ainda

- **Deploy na AWS:** faltam credencial, cluster e estado remoto do Terraform. Veja [docs/CICD.md](docs/CICD.md).
- **Laravel:** o `composer.json` pede o Laravel 12, mas a aplicação não o carrega.
- **Observabilidade:** há métricas, mas não há painel nem alerta.
- **Canary:** sobe ao lado da produção, mas não recebe tráfego dela.
- **Terraform:** usa EKS 1.30, versão que já saiu de suporte, e a API do cluster aceita qualquer origem.

## Próximos passos

1. Ativar o estado remoto do Terraform, com trava.
2. Atualizar as versões do EKS e dos nós.
3. Trocar a chave da AWS por OIDC e separar os ambientes, com aprovação para produção e destruição.
4. Refazer o canary para receber parte do tráfego.
5. Decidir se a aplicação usa o Laravel ou se ele sai do `composer.json`.
6. Só então criar o cluster na AWS, com limite de gasto e destruição testada.

## Documentação

- [Arquitetura](docs/ARCHITECTURE.md)
- [Implantação](docs/DEPLOYMENT.md)
- [CI/CD](docs/CICD.md)
- [Testes](docs/TESTING.md)
- [Terraform](terraform/README.md)
- [Acesso do GitHub à AWS](docs/IAM-SETUP.md)
- [Configuração do GitHub](docs/GITHUB-SETUP.md)
