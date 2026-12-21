output "cluster_name" {
  value = module.eks.cluster_name
}

output "cluster_endpoint" {
  value = module.eks.cluster_endpoint
}

output "frontend_bucket_name" {
  value = module.frontend_bucket.s3_bucket_id
}

output "frontend_url" {
  value = "http://${module.frontend_bucket.s3_bucket_website_endpoint}"
}

output "api_repository_url" {
  value = module.api_ecr.repository_url
}

output "api_role_arn" {
  value = module.api_irsa.arn
}
