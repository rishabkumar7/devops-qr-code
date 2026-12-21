# Lets GitHub Actions log in to AWS without stored access keys.
# Your account already has GitHub's OIDC provider; the module finds it by URL.
module "github_plan_role" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role"
  version = "~> 6.0"

  name            = "qr-code-github-plan"
  use_name_prefix = false # otherwise the module adds a random suffix to the name

  # Only workflows running in your repo can use this role
  enable_github_oidc     = true
  oidc_wildcard_subjects = ["${var.github_repo}:*"]

  # Plan only reads AWS, so read-only access is enough
  policies = {
    ReadOnlyAccess = "arn:aws:iam::aws:policy/ReadOnlyAccess"
  }

  # Plan also takes a lock while it runs, which means writing one small file
  create_inline_policy = true
  inline_policy_permissions = {
    ListStateBucket = {
      actions   = ["s3:ListBucket"]
      resources = [module.state_bucket.s3_bucket_arn]
    }
    ReadState = {
      actions   = ["s3:GetObject"]
      resources = ["${module.state_bucket.s3_bucket_arn}/infrastructure/terraform.tfstate"]
    }
    StateLock = {
      actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
      resources = ["${module.state_bucket.s3_bucket_arn}/infrastructure/terraform.tfstate.tflock"]
    }
  }

  tags = {
    Terraform = "true"
    Purpose   = "github-actions"
  }
}

# Lets the front-end pipeline upload the website.
module "github_deploy_role" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role"
  version = "~> 6.0"

  name            = "qr-code-github-deploy"
  use_name_prefix = false

  # Only jobs in the "production" environment can use this role, and those wait
  # for approval. Pull requests can't use it.
  enable_github_oidc = true
  oidc_subjects      = ["${var.github_repo}:environment:production"]

  create_inline_policy = true
  inline_policy_permissions = {
    ListFrontendBucket = {
      actions   = ["s3:ListBucket"]
      resources = ["arn:aws:s3:::${var.frontend_bucket_name}"]
    }
    UploadFrontend = {
      actions   = ["s3:PutObject", "s3:DeleteObject"]
      resources = ["arn:aws:s3:::${var.frontend_bucket_name}/*"]
    }
  }

  tags = {
    Terraform = "true"
    Purpose   = "github-actions"
  }
}
