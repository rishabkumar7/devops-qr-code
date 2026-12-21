# Checks the state bucket and the names the pipelines depend on.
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

override_data {
  target = module.state_bucket.data.aws_caller_identity.current[0]
  values = { account_id = "997229934832" }
}

override_data {
  target = module.github_plan_role.data.aws_caller_identity.current[0]
  values = { account_id = "997229934832" }
}

override_data {
  target = module.github_deploy_role.data.aws_caller_identity.current[0]
  values = { account_id = "997229934832" }
}

# AWS only assigns the ARN on creation, and the bucket policy is built from it
override_resource {
  target          = module.state_bucket.aws_s3_bucket.this[0]
  override_during = plan
  values = {
    id  = "test-state-bucket"
    arn = "arn:aws:s3:::test-state-bucket"
  }
}

run "state_bucket_is_protected" {
  command = plan

  assert {
    condition     = module.state_bucket.aws_s3_bucket_versioning_status == "Enabled"
    error_message = "Versioning must be on, so a bad state file can be rolled back."
  }

  assert {
    condition = anytrue([
      for s in try(jsondecode(module.state_bucket.s3_bucket_policy).Statement, []) :
      s.Effect == "Deny" && s.Action == "s3:*" && try(s.Condition.Bool["aws:SecureTransport"], "") == "false"
    ])
    error_message = "The state bucket must refuse requests that aren't over HTTPS."
  }

  assert {
    condition     = alltrue([for s in try(jsondecode(module.state_bucket.s3_bucket_policy).Statement, []) : s.Effect == "Deny"])
    error_message = "The state bucket's policy must not grant access to anyone."
  }
}

run "names_match_the_main_stack" {
  command = plan

  assert {
    condition     = can(regex("(?m)^bucket\\s*=\\s*\"${var.state_bucket_name}\"", file("../backend.hcl")))
    error_message = "bucket in infra/backend.hcl must be ${var.state_bucket_name}."
  }

  # The plan role in iam.tf can only read this one state path
  assert {
    condition     = can(regex("(?m)^key\\s*=\\s*\"infrastructure/terraform.tfstate\"", file("../backend.hcl"))) && var.state_bucket_name != ""
    error_message = "key in infra/backend.hcl must be infrastructure/terraform.tfstate, the path the plan role can read."
  }

  assert {
    condition     = can(regex("(?m)^region\\s*=\\s*\"${var.aws_region}\"", file("../backend.hcl")))
    error_message = "region in infra/backend.hcl must be ${var.aws_region}."
  }

  assert {
    condition     = can(regex("(?m)^frontend_bucket_name\\s*=\\s*\"${var.frontend_bucket_name}\"", file("../terraform.tfvars")))
    error_message = "The deploy role is for ${var.frontend_bucket_name}, which isn't frontend_bucket_name in infra/terraform.tfvars."
  }
}

run "role_names_are_fixed" {
  command = plan

  assert {
    condition     = module.github_plan_role.name == "qr-code-github-plan" && module.github_deploy_role.name == "qr-code-github-deploy"
    error_message = "The role names must not change: their ARNs are saved in GitHub's variables."
  }
}
