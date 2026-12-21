# Checks who can read and write the S3 buckets, and that k8s/api.yaml matches Terraform.
#
# Real AWS provider with fake keys: plans are worked out locally, so these tests
# need no AWS login and create nothing.
provider "aws" {
  region                      = "us-east-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

mock_provider "helm" {}

# The cluster has its own test file, so stand in for it here
override_module {
  target = module.eks
  outputs = {
    cluster_name                       = "qr-code-cluster"
    cluster_version                    = "1.37"
    cluster_endpoint                   = "https://example.com"
    cluster_certificate_authority_data = "dGVzdA=="
    oidc_provider_arn                  = "arn:aws:iam::997229934832:oidc-provider/example.com"
    eks_managed_node_groups            = {}
  }
}

override_module {
  target = module.eks_blueprints_addons
}

override_data {
  target = module.api_ecr.data.aws_caller_identity.current
  values = { account_id = "997229934832" }
}

override_data {
  target = module.frontend_bucket.data.aws_caller_identity.current[0]
  values = { account_id = "997229934832" }
}

override_data {
  target = module.qr_bucket.data.aws_caller_identity.current[0]
  values = { account_id = "997229934832" }
}

# AWS only assigns ARNs on creation, and the bucket policies are built from them
override_resource {
  target          = module.frontend_bucket.aws_s3_bucket.this[0]
  override_during = plan
  values = {
    id  = "qr-code-frontend-997229934832"
    arn = "arn:aws:s3:::qr-code-frontend-997229934832"
  }
}

override_resource {
  target          = module.qr_bucket.aws_s3_bucket.this[0]
  override_during = plan
  values = {
    id  = "qr-code-images-997229934832"
    arn = "arn:aws:s3:::qr-code-images-997229934832"
  }
}

run "website_bucket_is_read_only_to_the_public" {
  command = plan

  assert {
    condition = alltrue([
      for s in jsondecode(module.frontend_bucket.s3_bucket_policy).Statement :
      s.Action == "s3:GetObject" && s.Resource == "arn:aws:s3:::${var.frontend_bucket_name}/*"
      if s.Effect == "Allow"
    ])
    error_message = "The website bucket must only allow s3:GetObject on its own files."
  }
}

run "only_qr_codes_are_public" {
  command = plan

  assert {
    condition = alltrue([
      for s in jsondecode(module.qr_bucket.s3_bucket_policy).Statement :
      s.Action == "s3:GetObject" && s.Resource == "arn:aws:s3:::${var.qr_bucket_name}/qr_codes/*"
      if s.Effect == "Allow"
    ])
    error_message = "The QR code bucket must only allow s3:GetObject, and only under qr_codes/."
  }
}

run "api_can_only_upload_qr_codes" {
  command = plan

  assert {
    condition = [
      for s in jsondecode(module.api_irsa.iam_policy).Statement : [s.Effect, s.Action, s.Resource]
    ] == [["Allow", "s3:PutObject", "arn:aws:s3:::${var.qr_bucket_name}/qr_codes/*"]]
    error_message = "The API's role must only allow s3:PutObject under qr_codes/."
  }
}

run "kubernetes_manifest_matches_terraform" {
  command = plan

  assert {
    condition     = strcontains(file("../k8s/api.yaml"), "role/${module.api_irsa.name}\n")
    error_message = "k8s/api.yaml must use the IAM role ${module.api_irsa.name}."
  }

  assert {
    condition     = strcontains(file("../k8s/api.yaml"), "value: ${var.qr_bucket_name}\n")
    error_message = "BUCKET_NAME in k8s/api.yaml must be ${var.qr_bucket_name}."
  }

  assert {
    condition     = strcontains(file("../k8s/api.yaml"), ".dkr.ecr.${var.aws_region}.amazonaws.com/${var.api_repository_name}:")
    error_message = "The image in k8s/api.yaml must come from the ${var.api_repository_name} repository in ${var.aws_region}."
  }

  assert {
    condition     = strcontains(file("../k8s/api.yaml"), "http://${var.frontend_bucket_name}.s3-website-${var.aws_region}.amazonaws.com")
    error_message = "ALLOWED_ORIGINS in k8s/api.yaml must include the website's address, or browsers will block API calls."
  }
}
