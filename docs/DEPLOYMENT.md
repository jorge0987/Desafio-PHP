# Implantação

O cluster EKS nunca rodou na AWS. Esta página não é um roteiro testado de produção.

## Local, em contêiner

É o caminho que funciona hoje. Os comandos estão no [README](../README.md#como-rodar).

## Chart Helm

Dá para conferir os manifestos sem cluster:

```bash
helm lint helm/laravel-app
helm template laravel-app helm/laravel-app
```

Para instalar em um cluster local, falta resolver:

1. A conta de serviço `laravel-app-sa` precisa existir no namespace `laravel-demo`; o chart não a cria.
2. A imagem padrão está em um registro privado. O endereço vem de `global.imageRegistry`, `image.repository` e `image.tag`.
3. O HPA precisa do metrics-server.

O script `scripts/helm-deploy.sh` reúne os passos para EKS, mas não foi testado nesta versão. Em `status`, `rollback` e `delete` ele procura sempre no namespace `laravel-demo`, inclusive para staging.

## Manifestos em `k8s/`

São anteriores ao chart. Usam a porta 80, enquanto a imagem de `Dockerfile.k8s` escuta na 8080, e apontam para um registro privado. Não use como caminho de instalação.

## AWS

Antes da primeira criação do cluster:

1. Ativar o estado remoto. O bloco `backend "s3"` está comentado em `terraform/main.tf`, e um `apply` pelo CI perderia o estado junto com a máquina que o executou.
2. Atualizar a versão do EKS e a imagem dos nós.
3. Trocar a chave fixa por OIDC ([IAM-SETUP.md](IAM-SETUP.md)).
4. Definir um alerta de gasto. EKS, NAT Gateway, balanceador e nós são cobrados mesmo sem uso.
5. Ler o resultado do `terraform plan` antes de aplicar.

Para remover, desinstale primeiro os releases do Helm, para que o balanceador criado pelo Service seja apagado, e depois use `terraform destroy` com o mesmo estado que criou os recursos. Confira no console o que sobrou: com o estado perdido, o `destroy` termina com sucesso sem apagar nada.
