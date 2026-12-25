# Confere as políticas geradas, sem conta na AWS. As regras lidas são
# as do código; só as chamadas à AWS são simuladas.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

# ARNs já conhecidos no plano: as políticas dependem deles.
override_resource {
  target          = aws_iam_policy.boundary
  override_during = plan
  values          = { arn = "arn:aws:iam::123456789012:policy/desafio-php-boundary" }
}

override_resource {
  target          = aws_iam_openid_connect_provider.github
  override_during = plan
  values          = { arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com" }
}

override_resource {
  target          = aws_s3_bucket.state
  override_during = plan
  values          = { arn = "arn:aws:s3:::desafio-php-tfstate-123456789012" }
}

run "confianca_restrita_ao_ambiente" {
  command = plan

  assert {
    condition = alltrue([
      for key, doc in data.aws_iam_policy_document.trust :
      contains(flatten([for c in doc.statement[0].condition : c.values]), "repo:jorge0987/Desafio-PHP:environment:aws-${key}")
    ])
    error_message = "Cada papel só pode ser assumido pelo ambiente do GitHub de mesmo nome."
  }

  assert {
    condition     = alltrue([for c in data.aws_iam_policy_document.trust["apply"].statement[0].condition : c.test == "StringEquals"])
    error_message = "A confiança não pode aceitar curinga."
  }
}

run "apply_nao_escapa_do_teto" {
  command = plan

  assert {
    condition = alltrue([
      for s in data.aws_iam_policy_document.apply.statement :
      length(s.condition) == 1 if s.sid == "CriaPapelComTeto"
    ])
    error_message = "Criar papel precisa exigir o limite de permissões."
  }

  assert {
    condition     = length([for s in data.aws_iam_policy_document.apply.statement : s if s.effect == "Deny"]) == 1
    error_message = "Falta a proteção dos papéis do CI."
  }

  assert {
    condition = alltrue([
      for s in data.aws_iam_policy_document.apply.statement :
      !contains(s.resources, "*") if !contains(["LeIam"], s.sid)
    ])
    error_message = "Escrita no IAM não pode valer para a conta inteira."
  }
}

run "estado_privado" {
  command = plan

  assert {
    condition     = aws_s3_bucket_public_access_block.state.restrict_public_buckets && aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled"
    error_message = "O bucket do estado precisa ser privado e versionado."
  }
}
