# Aplicado uma vez, por uma pessoa, antes de tudo. Cria o que o CI precisa para
# funcionar sem chave: o bucket do estado, a confiança no GitHub e os papéis.

terraform {
  required_version = "~> 1.17"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }
}

provider "aws" {
  region = var.region
}

variable "region" {
  description = "Região da AWS."
  type        = string
  default     = "us-east-1"
}

variable "name" {
  description = "Prefixo dos recursos. Deve ser igual ao de terraform/."
  type        = string
  default     = "desafio-php"
}

variable "repository" {
  description = "Repositório do GitHub que pode assumir os papéis."
  type        = string
  default     = "jorge0987/Desafio-PHP"
}

data "aws_caller_identity" "current" {}

locals {
  account    = data.aws_caller_identity.current.account_id
  own_roles  = "arn:aws:iam::${local.account}:role/${var.name}-*"
  own_policy = "arn:aws:iam::${local.account}:policy/${var.name}-*"

  # Cada papel só pode ser assumido por um job no ambiente do GitHub de mesmo nome.
  environments = {
    plan  = "aws-plan"
    apply = "aws-apply"
  }
}

resource "aws_s3_bucket" "state" {
  bucket = "${var.name}-tfstate-${local.account}"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "trust" {
  for_each = local.environments

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.repository}:environment:${each.value}"]
    }
  }
}

resource "aws_iam_role" "ci" {
  for_each = local.environments

  name                 = "${var.name}-ci-${each.key}"
  assume_role_policy   = data.aws_iam_policy_document.trust[each.key].json
  max_session_duration = 3600
}

# Teto dos papéis que o Terraform cria: nenhum deles administra o IAM.
data "aws_iam_policy_document" "boundary" {
  statement {
    sid         = "TudoMenosIdentidade"
    not_actions = ["iam:*", "organizations:*", "account:*", "sts:AssumeRole"]
    resources   = ["*"]
  }

  # O EKS Auto Mode cria perfis de instância e entrega o papel aos nós.
  statement {
    sid = "PerfisDeInstancia"
    actions = [
      "iam:AddRoleToInstanceProfile",
      "iam:CreateInstanceProfile",
      "iam:DeleteInstanceProfile",
      "iam:GetInstanceProfile",
      "iam:ListInstanceProfiles",
      "iam:RemoveRoleFromInstanceProfile",
      "iam:TagInstanceProfile",
    ]
    resources = ["*"]
  }

  statement {
    sid       = "EntregaDePapel"
    actions   = ["iam:PassRole"]
    resources = [local.own_roles]
  }

  statement {
    sid       = "PapeisDosServicos"
    actions   = ["iam:CreateServiceLinkedRole"]
    resources = ["arn:aws:iam::*:role/aws-service-role/*"]
  }
}

resource "aws_iam_policy" "boundary" {
  name   = "${var.name}-boundary"
  policy = data.aws_iam_policy_document.boundary.json
}

resource "aws_iam_role_policy_attachment" "plan" {
  role       = aws_iam_role.ci["plan"].name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_iam_role_policy_attachment" "apply" {
  role       = aws_iam_role.ci["apply"].name
  policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

# O PowerUserAccess não mexe no IAM. Aqui entra só o que o cluster precisa,
# restrito ao prefixo do projeto e sempre com o teto acima.
data "aws_iam_policy_document" "apply" {
  statement {
    sid       = "CriaPapelComTeto"
    actions   = ["iam:CreateRole", "iam:AttachRolePolicy", "iam:PutRolePolicy", "iam:PutRolePermissionsBoundary"]
    resources = [local.own_roles]

    condition {
      test     = "StringEquals"
      variable = "iam:PermissionsBoundary"
      values   = [aws_iam_policy.boundary.arn]
    }
  }

  statement {
    sid = "MantemPapeis"
    actions = [
      "iam:DeleteRole",
      "iam:DeleteRolePolicy",
      "iam:DetachRolePolicy",
      "iam:PassRole",
      "iam:TagRole",
      "iam:UntagRole",
      "iam:UpdateAssumeRolePolicy",
    ]
    resources = [local.own_roles]
  }

  statement {
    sid = "MantemPoliticas"
    actions = [
      "iam:CreatePolicy",
      "iam:CreatePolicyVersion",
      "iam:DeletePolicy",
      "iam:DeletePolicyVersion",
      "iam:TagPolicy",
    ]
    resources = [local.own_policy]
  }

  statement {
    sid = "MantemOidcDoCluster"
    actions = [
      "iam:CreateOpenIDConnectProvider",
      "iam:DeleteOpenIDConnectProvider",
      "iam:TagOpenIDConnectProvider",
    ]
    resources = ["arn:aws:iam::${local.account}:oidc-provider/oidc.eks.*"]
  }

  statement {
    sid       = "LeIam"
    actions   = ["iam:Get*", "iam:List*"]
    resources = ["*"]
  }

  # O papel não altera o próprio teto nem os papéis do CI.
  statement {
    sid    = "ProtegeOsPapeisDoCi"
    effect = "Deny"
    actions = [
      "iam:Attach*", "iam:Create*", "iam:Delete*", "iam:Detach*", "iam:Put*", "iam:Set*", "iam:Update*",
    ]
    resources = [
      aws_iam_policy.boundary.arn,
      "arn:aws:iam::${local.account}:role/${var.name}-ci-*",
      aws_iam_openid_connect_provider.github.arn,
    ]
  }
}

resource "aws_iam_role_policy" "apply" {
  name   = "iam-restrito"
  role   = aws_iam_role.ci["apply"].name
  policy = data.aws_iam_policy_document.apply.json
}

# O plan só lê, mas a trava do estado é um arquivo no bucket.
data "aws_iam_policy_document" "plan" {
  statement {
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.state.arn}/desafio-php/terraform.tfstate.tflock"]
  }
}

resource "aws_iam_role_policy" "plan" {
  name   = "trava-do-estado"
  role   = aws_iam_role.ci["plan"].name
  policy = data.aws_iam_policy_document.plan.json
}

output "state_bucket" {
  description = "Variável TF_STATE_BUCKET no GitHub."
  value       = aws_s3_bucket.state.id
}

output "role_arns" {
  description = "Variáveis AWS_PLAN_ROLE_ARN e AWS_APPLY_ROLE_ARN no GitHub."
  value       = { for key, role in aws_iam_role.ci : key => role.arn }
}

output "permissions_boundary_arn" {
  description = "Variável permissions_boundary_arn de terraform/."
  value       = aws_iam_policy.boundary.arn
}
