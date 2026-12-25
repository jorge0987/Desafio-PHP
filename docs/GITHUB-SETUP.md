# Configuração do GitHub

O CI/CD ainda não está pronto para uso com a AWS. Veja as limitações em [CICD.md](CICD.md).

## Credencial da AWS

O caminho indicado é OIDC com papel de menor privilégio, sem chave guardada no GitHub. A mudança ainda não foi feita. Os passos estão em [IAM-SETUP.md](IAM-SETUP.md).

Enquanto isso, os workflows leem dois secrets, `AWS_ACCESS_KEY_ID` e `AWS_SECRET_ACCESS_KEY`. Não cadastre neles chave pessoal nem chave de administrador. A região e o repositório ECR estão escritos nos próprios workflows, não em secrets.

## Proteções a ativar

- Proteção da `main`: PR obrigatório e checagens aprovadas antes do merge.
- Ambientes `staging` e `production` com revisor obrigatório. O `infrastructure.yml` também usa `staging-destroy` e `production-destroy`.
- Verificação de segredos e bloqueio de envio (`secret scanning` e `push protection`).
- Actions de terceiros fixadas pelo SHA do commit.

## Cuidados

- Um push na `main` que muda `app/` ou `helm/` tenta publicar a imagem e implantar em staging. Um que muda `terraform/` tenta executar o `plan`.
- As opções manuais `apply` e `destroy` agem na conta da credencial cadastrada.
