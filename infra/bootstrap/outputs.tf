output "state_bucket_name" {
  description = "Put this in infra/backend.hcl as bucket"
  value       = module.state_bucket.s3_bucket_id
}
output "github_plan_role_arn" {
  description = "Put this in the AWS_ROLE_ARN variable in GitHub"
  value       = module.github_plan_role.arn
}

output "github_deploy_role_arn" {
  description = "Put this in the AWS_DEPLOY_ROLE_ARN variable of the production environment in GitHub"
  value       = module.github_deploy_role.arn
}
