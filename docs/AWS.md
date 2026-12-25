# Da máquina local à AWS

**Nada desta versão foi aplicado.** O plano do Terraform é testado com um provedor simulado, o que confere a lógica, não a resposta da AWS. Criar o cluster gera cobrança por hora, mesmo sem uso.

## 1. Preparar a conta (uma vez, por uma pessoa)

```bash
cd terraform/bootstrap
terraform init
terraform apply
```

Cria o bucket do estado, a confiança no GitHub por OIDC e dois papéis:

| Papel | Quem assume | O que pode |
|---|---|---|
| `desafio-php-ci-plan` | Job no ambiente `aws-plan` | Ler a conta e travar o estado |
| `desafio-php-ci-apply` | Job no ambiente `aws-apply` | Criar os recursos. No IAM, só papéis `desafio-php-*`, sempre com limite de permissões |

O estado do `bootstrap` fica na máquina de quem o aplicou. Guarde o arquivo em lugar seguro: ele não vai para o Git.

## 2. Configurar o GitHub

1. Crie os ambientes `aws-plan` e `aws-apply`. **Ponha revisor obrigatório no `aws-apply`.** Sem isso, um disparo aplica sem ninguém conferir o plano. Limite os dois à branch `main`.
2. Cadastre as variáveis do repositório:

| Variável | Valor |
|---|---|
| `AWS_PLAN_ROLE_ARN`, `AWS_APPLY_ROLE_ARN` | Saída `role_arns` do `bootstrap` |
| `TF_STATE_BUCKET` | Saída `state_bucket` |
| `TF_PERMISSIONS_BOUNDARY_ARN` | Saída `permissions_boundary_arn` |
| `TF_ADMIN_ROLE_ARNS` | Lista em JSON, como `["arn:aws:iam::CONTA:role/admin"]` |
| `TF_MONTHLY_BUDGET_USD` | Gasto mensal que dispara o alerta |

3. Cadastre o secret `TF_BUDGET_EMAIL`.
4. Apague os secrets `AWS_ACCESS_KEY_ID` e `AWS_SECRET_ACCESS_KEY`, de agosto de 2025, e desative essa chave na AWS. Nenhum workflow a usa mais.
5. Proteja a `main`: PR obrigatório e os jobs do workflow `CI` como checagem exigida. Ligue `secret scanning` e `push protection`.

O repositório é público, e o log do plano também: ele mostra o número da conta e os nomes dos recursos.

## 3. Criar o cluster

Dispare o workflow **Infraestrutura** com `plan`, leia, e depois com `apply`. O `apply` refaz o plano: se algo mudou na conta entre a aprovação e a execução, ele aplica o estado novo.

A API do cluster fica fechada para a internet. Para usar o `kubectl` de fora da VPC, inclua a sua rede em `api_allowed_cidrs`.

## 4. Instalar os componentes

Na ordem: Traefik com Gateway API, Prometheus Operator, Argo Rollouts com o plugin da Gateway API e Argo CD. As versões e os valores testados estão em `scripts/cluster.sh` e `deploy/local/`. Use o plugin `linux-arm64` se o controlador rodar em nó ARM.

Depois:

```bash
kubectl apply -f deploy/argocd/application.yaml
```

## Remover

1. `kubectl -n argocd delete application desafio-php` e desinstale o Traefik, para o balanceador ser apagado.
2. Aplique com `deletion_protection = false`.
3. Dispare **Infraestrutura** com `destroy` e escreva `desafio-php` na confirmação.
4. Confira no console se sobrou balanceador ou disco.
