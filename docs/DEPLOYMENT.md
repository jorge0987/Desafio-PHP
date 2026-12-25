# Implantação

O cluster EKS nunca rodou na AWS. Esta página não é um roteiro testado de produção.

## Local, em contêiner

É o caminho que funciona hoje. Os comandos estão no [README](../README.md#como-rodar).

## Chart Helm

Dá para conferir os manifestos sem cluster:

```bash
helm lint helm/laravel-app --set image.tag=teste
helm template laravel-app helm/laravel-app --set image.tag=teste
```

Para instalar em um cluster local com metrics-server, use uma imagem que o cluster alcance:

```bash
helm upgrade --install laravel-app helm/laravel-app \
  --namespace laravel --create-namespace \
  --set global.imageRegistry=localhost:5000 \
  --set image.repository=desafio-php \
  --set image.tag=teste \
  --set service.type=NodePort \
  --wait
```

O `scripts/helm-deploy.sh` instala, consulta, volta a versão e remove, com os mesmos nomes de release do workflow. Ele age no contexto atual do `kubectl`.

## AWS

Antes da primeira criação do cluster:

1. Ativar o estado remoto. O bloco `backend "s3"` está comentado em `terraform/main.tf`, e um `apply` pelo CI perderia o estado junto com a máquina que o executou.
2. Atualizar a versão do EKS e a imagem dos nós.
3. Trocar a chave fixa por OIDC ([IAM-SETUP.md](IAM-SETUP.md)).
4. Definir um alerta de gasto. EKS, NAT Gateway, balanceador e nós são cobrados mesmo sem uso.
5. Ler o resultado do `terraform plan` antes de aplicar.

Para remover, desinstale primeiro os releases do Helm, para que o balanceador criado pelo Service seja apagado, e depois use `terraform destroy` com o mesmo estado que criou os recursos. Confira no console o que sobrou: com o estado perdido, o `destroy` termina com sucesso sem apagar nada.
