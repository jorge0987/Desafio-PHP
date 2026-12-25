# Terraform

Desenho de um cluster EKS para o serviço. **Nunca foi aplicado na AWS.** O código passa em `terraform fmt` e `terraform validate`; isso confere formato, sintaxe e tipos, não prova que a infraestrutura sobe.

## O que está definido

| Arquivo | Conteúdo |
|---|---|
| `vpc.tf` | VPC em 3 zonas, sub-redes públicas e privadas, 1 NAT Gateway |
| `eks.tf` | EKS 1.30, segredos cifrados por KMS, grupo de nós ARM64 spot, CoreDNS, kube-proxy e VPC CNI |
| `ecr.tf` | 4 repositórios de imagem, com verificação no envio |
| `iam.tf` | Papéis para o controlador de balanceador, EBS CSI, autoscaler e CloudWatch |
| `addons.tf` | Controlador de balanceador da AWS, desligado em `terraform.tfvars` |

Os papéis do EBS CSI, do autoscaler e do CloudWatch existem, mas nenhum desses componentes é instalado. O metrics-server também não é, e o HPA do chart precisa dele.

## Conferir sem conta na AWS

```bash
terraform fmt -check
terraform init -backend=false
terraform validate
```

## Antes de aplicar

- **Estado remoto:** o bloco `backend "s3"` está comentado em `main.tf`. Pelo CI, o estado se perderia no fim do job, e um `destroy` posterior não apagaria nada.
- **Versões:** o EKS 1.30 saiu de suporte, e os nós usam Amazon Linux 2.
- **Acesso:** a API do cluster aceita qualquer origem (`0.0.0.0/0`).
- **Custo:** EKS, NAT Gateway, nós e balanceador são cobrados mesmo sem uso. Defina um alerta de gasto antes.
