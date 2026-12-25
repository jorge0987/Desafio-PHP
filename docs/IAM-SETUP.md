# Acesso do GitHub Actions à AWS

**Situação atual:** os workflows esperam uma chave fixa nos secrets `AWS_ACCESS_KEY_ID` e `AWS_SECRET_ACCESS_KEY`. A troca por OIDC descrita aqui ainda não foi feita.

Não use `AdministratorAccess` para o CI. Uma chave fixa com acesso total, se vazar, entrega a conta inteira.

## Caminho indicado: OIDC

Com OIDC, o GitHub pede à AWS uma credencial temporária para cada job, e nenhuma chave fica guardada.

1. Criar na conta AWS o provedor de identidade `https://token.actions.githubusercontent.com`, com público `sts.amazonaws.com`.
2. Criar um papel por função, com confiança limitada a este repositório e ao ambiente do GitHub.
3. Trocar a chave nos workflows por `role-to-assume` e dar ao job a permissão `id-token: write`.
4. Apagar os secrets da chave e desativar a chave na AWS.

Exemplo de política de confiança para o ambiente `staging`. Troque `CONTA` pelo número da conta:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::CONTA:oidc-provider/token.actions.githubusercontent.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
          "token.actions.githubusercontent.com:sub": "repo:jorge0987/Desafio-PHP:environment:staging"
        }
      }
    }
  ]
}
```

O valor de `sub` muda conforme o job usa ambiente, branch ou PR. Confira o formato na [documentação do GitHub](https://docs.github.com/actions/deployment/security-hardening-your-deployments/configuring-openid-connect-in-amazon-web-services).

## Papéis sugeridos

| Papel | Permissão | Quem usa |
|---|---|---|
| Publicar imagem | Envio apenas ao repositório ECR da aplicação | Job `publish` |
| Implantar | `eks:DescribeCluster` no cluster e acesso no Kubernetes só ao namespace | Jobs de deploy |
| Planejar | Leitura dos recursos e do estado do Terraform | `plan` |
| Aplicar | Criação dos recursos do projeto, com limite de permissões e aprovação manual | `apply` e `destroy` |

O papel de aplicar precisa criar papéis de IAM. Sem um limite de permissões (`permissions boundary`), ele poderia criar um papel mais forte que ele mesmo.

Este repositório ainda não traz as políticas prontas. Elas devem ser escritas e testadas junto com a mudança nos workflows.
