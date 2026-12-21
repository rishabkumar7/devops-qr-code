variable "aws_region" {
  description = "AWS region for the state bucket. Must match region in infra/backend.hcl"
  type        = string
  default     = "us-east-1"
}

variable "state_bucket_name" {
  description = "Name of the state bucket. Must match bucket in infra/backend.hcl"
  type        = string
  default     = "qr-code-state-bucket"
}
variable "github_repo" {
  description = "GitHub repo allowed to use the CI role, as owner/name"
  type        = string
  default     = "Lavale1012/devops-qr-code-proj"
}
