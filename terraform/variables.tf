variable "name" {
  description = "Nome do cluster e prefixo dos recursos. Os papéis do CI só alcançam este prefixo."
  type        = string
  default     = "desafio-php"
}

variable "region" {
  description = "Região da AWS."
  type        = string
  default     = "us-east-1"
}

variable "kubernetes_version" {
  description = "Versão do EKS. A 1.37 tem suporte padrão até 01/12/2027."
  type        = string
  default     = "1.37"
}

variable "vpc_cidr" {
  description = "Faixa de endereços da VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "high_availability_nat" {
  description = "Um NAT Gateway por zona. Desligado, usa um só: custa menos, mas a queda da zona dele corta a saída das outras."
  type        = bool
  default     = false
}

variable "api_allowed_cidrs" {
  description = "Redes que acessam a API do cluster pela internet. Vazio: só de dentro da VPC."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for cidr in var.api_allowed_cidrs : can(cidrhost(cidr, 0)) && tonumber(split("/", cidr)[1]) >= 16])
    error_message = "Use redes válidas de /16 ou menores. A API do cluster não pode ficar aberta para a internet."
  }
}

variable "admin_role_arns" {
  description = "Papéis do IAM com acesso de administrador ao cluster."
  type        = list(string)

  validation {
    condition     = length(var.admin_role_arns) > 0 && alltrue([for arn in var.admin_role_arns : can(regex("^arn:aws:iam::[0-9]{12}:role/", arn))])
    error_message = "Informe ao menos um papel do IAM. Sem ele, ninguém entra no cluster."
  }
}

variable "permissions_boundary_arn" {
  description = "Limite de permissões dos papéis criados aqui. Vem de terraform/bootstrap."
  type        = string
}

variable "deletion_protection" {
  description = "Impede apagar o cluster. Para destruir, aplique antes com false."
  type        = bool
  default     = true
}

variable "monthly_budget_usd" {
  description = "Gasto mensal, em dólares, que dispara o alerta."
  type        = number
}

variable "budget_email" {
  description = "Quem recebe o alerta de gasto."
  type        = string
}
