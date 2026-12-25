# Testes

## Hoje

Não há teste automatizado da aplicação. O workflow `application.yml` chama PHPCS, PHPStan e PHPUnit, mas ignora as falhas, e a pasta `tests/` não existe.

Conferências que funcionam sem conta na AWS:

```bash
helm lint helm/laravel-app
terraform -chdir=terraform init -backend=false
terraform -chdir=terraform validate
```

O `terraform fmt -check` reprova hoje em `eks.tf` e `terraform.tfvars`.

Com o contêiner do [README](../README.md#como-rodar) no ar:

```bash
curl -f http://localhost:8080/
curl -f "http://localhost:8080/stress?duration=2"
```

Use `/` para saber se o PHP responde. `/health` só mostra que o nginx está de pé.

## Carga com k6

Os scripts em `benchmarks/k6-scripts` são rascunhos e não há resultado publicado. Eles usam `http://localhost:8080`, ou o endereço da variável `BASE_URL`:

```bash
mkdir -p benchmarks/results
k6 run -e BASE_URL=http://localhost:8080 benchmarks/k6-scripts/smoke-test.js
```

O teste de fumaça reprova mesmo com o serviço saudável: ele pede `/api/status`, rota que não existe. O teste de estresse mede só `/health`, ou seja, o nginx.

Para publicar um número de desempenho, guarde junto o arquivo de resultado, o commit, a máquina, os limites de CPU e memória e o comando usado.

## Falta fazer

- Testes das rotas do `index.php`, inclusive 404 e limite do `/stress`.
- Construir e iniciar a imagem em cada PR.
- Instalar o chart em um cluster local dentro do CI.
- Medir queda de pod, PHP travado, troca de versão e escala do HPA, com pedidos perdidos e tempo de volta.
