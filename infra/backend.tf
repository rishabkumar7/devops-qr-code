# Backend blocks can't use variables, so the settings live in backend.hcl:
#   terraform init -backend-config=backend.hcl
terraform {
  backend "s3" {}
}
