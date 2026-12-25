# CI/CD

**A AWS ainda não está configurada.** Os passos que dependem dela nunca foram exercitados, e hoje falhariam.

| Workflow | Quando dispara | O que faz | Usa a AWS? |
|---|---|---|---|
| `application.yml` | PR e push na `main` que mudam `app/`, `helm/`, os scripts k6 ou o próprio arquivo | Qualidade, chart, imagem ARM64, teste de fumaça e Trivy | Não |
| `application.yml` | Manual | O mesmo; depois publica no ECR e faz deploy. Também faz rollback e mostra o estado | Sim |
| `infrastructure.yml` | PR e push na `main` que mudam `terraform/` ou o próprio arquivo | `fmt` e `validate` | Não |
| `infrastructure.yml` | Manual | `plan`, `apply` e `destroy` | Sim |
| `full-stack.yml` | Manual | Infraestrutura e aplicação em sequência | Sim |
| `testing.yml` | Manual | Testes k6 e conferências no cluster | Sim |

## O que reprova um PR

- PHPCS, PHPStan ou teste de rota com falha.
- Chart que não passa no `helm lint` ou não gera os manifestos.
- Imagem que não constrói ou não responde nas rotas.
- Vulnerabilidade crítica na imagem. As altas aparecem no log, mas não reprovam.

## Deploy manual

1. Os jobs de qualidade, chart e imagem precisam passar.
2. A imagem que o Trivy verificou é a que vai para o ECR, com o SHA do commit como tag.
3. O deploy vai para staging. Se o alvo for produção, segue para ela depois que staging passa.
4. O health check chama `/health`, que passa pelo PHP. Sem resposta, o job reprova em staging e em produção.

## Limitações conhecidas

- **Canary sem tráfego:** ele cria um Service próprio e não recebe pedidos da produção. A conferência de log dele só lê as últimas 10 linhas de cada pod.
- **`apply` não é alcançado:** depende do job de `plan`, que é pulado quando a ação é `apply`.
- **Sem volta automática de versão:** existe só o disparo manual de rollback.
- **Estado do Terraform:** fica no disco da máquina do CI e se perde no fim do job.
- **`full-stack.yml` não passa pelo Trivy** nem pelos testes.
- **Sem aprovação:** os ambientes do GitHub não têm revisor obrigatório ([GITHUB-SETUP.md](GITHUB-SETUP.md)).
- **Credencial:** os disparos manuais leem chave fixa da AWS. O caminho indicado é OIDC, ainda não feito ([IAM-SETUP.md](IAM-SETUP.md)).

Não dispare os workflows que usam a AWS antes de resolver a credencial e o estado do Terraform.
