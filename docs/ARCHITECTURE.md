# Arquitetura

## Caminho de um pedido

```text
cliente -> Gateway (Traefik) -> Service -> pod [ nginx :8080 -> PHP-FPM 127.0.0.1:9000 ]
                 |
                 +-- durante uma entrega, uma parte vai para o Service da versão nova
```

Cada pod tem dois contêineres, um processo principal em cada:

- **nginx:** recebe HTTP na porta 8080. A porta 8081 é interna e serve probes e métricas.
- **php:** só PHP-FPM, acessível apenas de dentro do pod.

Se o PHP-FPM morre, o Kubernetes vê o contêiner terminar e o reinicia. Com os dois processos em um contêiner só, essa queda ficava escondida.

## Escolhas

| Escolha | Motivo |
|---|---|
| PHP puro, sem framework | O Laravel estava no `composer.json`, mas nada o carregava. Sem ele, a imagem não tem dependência em produção |
| Gateway API no lugar de Ingress | Permite dividir o tráfego entre versões sem anotação de fabricante |
| Argo Rollouts | A versão nova recebe uma parte do tráfego e é retirada sozinha se a taxa de erro subir |
| Argo CD | O cluster segue o que está na `main`. O CI não precisa de acesso ao cluster |
| Número fixo de processos PHP | A memória máxima do pod é conhecida: 8 processos x 32 MiB + 64 MiB de opcache |
| Sem limite de CPU | O limite atrasa pedidos mesmo com CPU livre no nó. A memória tem limite |
| EKS Auto Mode | A AWS cuida de nós, discos, rede e balanceador. Custa um adicional por nó |
| GitHub Container Registry | A imagem é pública; não precisa de registro na AWS |

## Saúde

| Probe | Rota | O que prova |
|---|---|---|
| Startup | `/started`, na porta 8081 | O código do serviço responde. Uma versão quebrada nunca recebe tráfego |
| Readiness | `/ready`, na porta 8081 | O PHP-FPM está de pé. Não passa pela fila: um pico de carga não tira os pods do ar todos juntos |
| Liveness | `/livez`, na porta 8081 | Só o nginx. Pico de carga no PHP não reinicia o pod |

No desligamento, o nginx continua atendendo por 10 segundos enquanto o pod sai do balanceamento. O PHP-FPM para depois dele e termina os pedidos em andamento.

## Segurança

- Roda no nível `restricted` do Kubernetes: sem root, sem capacidades, disco somente leitura, `seccomp` padrão.
- O pod não recebe credencial da API do Kubernetes.
- A rede aceita só o Gateway (8080) e o Prometheus (8081). Nenhuma saída é permitida.
- `/metrics`, `/started` e `/ready` não existem na porta pública. `/stress` vem desligada.
- As imagens base são fixadas por digest. A imagem publicada leva assinatura, SBOM e proveniência.

## Desenho para a AWS

Escrito em `terraform/` e **não aplicado a partir desta versão**: VPC em três zonas, EKS 1.37 em Auto Mode, API do cluster fechada para a internet por padrão, alerta de gasto e estado remoto com trava. O caminho está em [AWS.md](AWS.md).

## Limites conhecidos

- Não há TLS no chart. Ele deve terminar no Gateway, com certificado do ambiente.
- A análise da entrega usa as métricas do Traefik. Outro Gateway exige trocar a consulta em `templates/rollout.yaml` e em `templates/monitoring.yaml`.
- Sem tráfego na versão nova, não há medida, e a entrega para à espera de uma pessoa. É de propósito: silêncio não é aprovação. O alerta `DesafioPhpEntregaParada` avisa.
- Não há rastreamento distribuído. O log do nginx traz `request_id`, repassado ao PHP.
- A assinatura da imagem é gerada, mas o cluster ainda não a exige na entrada.
