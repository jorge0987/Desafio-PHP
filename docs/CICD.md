# CI/CD

O caminho dos workflows até a AWS nunca foi exercitado, porque o cluster nunca existiu. Esta página descreve o que está escrito e o que impede de funcionar.

| Workflow | Quando dispara | O que faz |
|---|---|---|
| `application.yml` | Push na `main` e PR que mudam `app/` ou `helm/`; manual | Qualidade, imagem ARM64, verificação com Trivy, deploy com Helm |
| `infrastructure.yml` | Push na `main` que muda `terraform/`; manual | `plan`, `apply` e `destroy` |
| `full-stack.yml` | Manual | Infraestrutura e aplicação em sequência |
| `testing.yml` | Agenda diária; manual | Testes k6 e conferências no cluster |

Mudança no próprio `application.yml` ou `infrastructure.yml` também dispara o workflow no push para a `main`.

Em PR, o `application.yml` só executa a etapa de qualidade. Não constrói a imagem.

## Limitações conhecidas

- **Qualidade não reprova:** os três comandos terminam com `|| true`.
- **Produção não é alcançada:** o job exige staging com sucesso, mas staging é pulado quando o alvo é produção.
- **`apply` não é alcançado:** depende do job de `plan`, que é pulado quando a ação é `apply`.
- **Canary sem tráfego:** ele cria um Service próprio e não recebe pedidos da produção.
- **Checagem final de produção não reprova:** o laço termina com sucesso mesmo sem resposta.
- **Sem volta automática de versão:** existe só o disparo manual de rollback.
- **Estado do Terraform:** fica no disco da máquina do CI e se perde no fim do job.
- **Nome do cluster:** `testing.yml` e `full-stack.yml` procuram `laravel-cluster`; o Terraform define `laravel-swoole-cluster`.
- **Destruição agendada:** o `full-stack.yml` não espera o prazo escolhido; pede a destruição na hora.
- **Credencial:** os workflows usam chave fixa da AWS. O caminho indicado é OIDC, ainda não feito ([IAM-SETUP.md](IAM-SETUP.md)).

Não dispare os workflows que usam a AWS antes de resolver a credencial e o estado do Terraform.
