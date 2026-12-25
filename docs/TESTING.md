# Testes

## Aplicação

Os testes sobem o `index.php` no servidor embutido do PHP e conferem as rotas por HTTP. Os três comandos rodam no CI e reprovam o PR:

```bash
cd app
composer install
vendor/bin/phpcs --standard=PSR12 src tests
vendor/bin/phpstan analyse src tests --level=5
vendor/bin/phpunit tests
```

## Chart e Terraform, sem conta na AWS

```bash
helm lint helm/laravel-app --set image.tag=teste
terraform -chdir=terraform fmt -check
terraform -chdir=terraform init -backend=false
terraform -chdir=terraform validate
```

## Imagem

`app/build-and-test.sh` constrói a imagem, sobe o compose e confere `/health`, `/ready`, `/ping`, `/info` e `/metrics`.

## Carga com k6

Os scripts em `benchmarks/k6-scripts` usam `http://localhost:8080`, ou o endereço da variável `BASE_URL`:

```bash
mkdir -p benchmarks/results
k6 run -e BASE_URL=http://localhost:8080 benchmarks/k6-scripts/smoke-test.js
```

- `smoke-test.js`: 30 segundos. Reprova se alguma rota falhar e mostra a rota, o status e o corpo recebidos. O CI roda por 10 segundos e, se reprovar, mostra também os logs do contêiner.
- `load-test.js`: 16 minutos, até 100 usuários.
- `stress-test.js`: 35 minutos, até 1000 usuários.

Não há resultado publicado dos dois últimos. Para publicar um número de desempenho, guarde junto o arquivo de resultado, o commit, a máquina, os limites de CPU e memória e o comando usado.

## Falta fazer

- Instalar o chart em um cluster local dentro do CI. Até aqui, esse teste foi feito à mão.
- Repetir os testes de falha na AWS, com nós ARM64 e o balanceador real.
