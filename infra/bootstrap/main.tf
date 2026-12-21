# Creates the S3 bucket that holds the Terraform state for infra/.
#
# Run this once, before the first `terraform init` in infra/:
#   cd infra/bootstrap && terraform init && terraform apply
#
# It lives in its own folder with its own state (kept on your machine), so
# `terraform destroy` in infra/ never deletes the bucket it stores state in.
terraform {
  required_version = ">= 1.5.7"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

module "state_bucket" {
  source  = "terraform-aws-modules/s3-bucket/aws"
  version = "~> 5.0"

  bucket = var.state_bucket_name

  # Keeps every old copy of the state file, so a bad apply can be undone
  versioning = {
    enabled = true
  }

  server_side_encryption_configuration = {
    rule = {
      apply_server_side_encryption_by_default = {
        sse_algorithm = "AES256"
      }
    }
  }

  # State can contain secrets, so nothing in this bucket is ever public
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true

  # Refuse any request that isn't over HTTPS
  attach_deny_insecure_transport_policy = true

  # force_destroy is left off on purpose: Terraform can't delete this bucket
  # while it still holds state files.

  tags = {
    Terraform = "true"
    Purpose   = "terraform-state"
  }
}
