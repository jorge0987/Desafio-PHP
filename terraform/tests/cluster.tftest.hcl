# Plano completo com um provedor simulado: roda sem conta na AWS.

mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = { names = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d"] }
  }
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012", arn = "arn:aws:iam::123456789012:role/teste" }
  }
  mock_data "aws_iam_session_context" {
    defaults = { issuer_arn = "arn:aws:iam::123456789012:role/teste" }
  }
}

mock_provider "tls" {}
mock_provider "time" {}

variables {
  admin_role_arns          = ["arn:aws:iam::123456789012:role/admin"]
  permissions_boundary_arn = "arn:aws:iam::123456789012:policy/desafio-php-boundary"
  monthly_budget_usd       = 50
  budget_email             = "alerta@example.com"
}

run "padrao_seguro" {
  command = plan

  assert {
    condition     = module.eks.cluster_name == "desafio-php"
    error_message = "Nome do cluster inesperado."
  }

  assert {
    condition     = length(module.vpc.private_subnets) == 3 && length(module.vpc.natgw_ids) == 1
    error_message = "O padrão deve ter três zonas e um NAT Gateway."
  }

  assert {
    condition     = length(aws_budgets_budget.monthly.notification) == 2
    error_message = "Faltam alertas de gasto."
  }
}

run "nat_por_zona" {
  command = plan
  variables { high_availability_nat = true }

  assert {
    condition     = length(module.vpc.natgw_ids) == 3
    error_message = "Com alta disponibilidade, cada zona precisa do seu NAT Gateway."
  }
}

run "recusa_api_aberta" {
  command = plan
  variables { api_allowed_cidrs = ["0.0.0.0/0"] }
  expect_failures = [var.api_allowed_cidrs]
}

run "recusa_cluster_sem_administrador" {
  command = plan
  variables { admin_role_arns = [] }
  expect_failures = [var.admin_role_arns]
}
