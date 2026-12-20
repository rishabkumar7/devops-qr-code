# Private registry for the API's Docker images
module "api_ecr" {
  source  = "terraform-aws-modules/ecr/aws"
  version = "~> 3.0"

  repository_name         = var.api_repository_name
  repository_force_delete = true # lets terraform destroy delete the registry even with images in it

  repository_lifecycle_policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep only the 10 newest images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })

  tags = merge({ Terraform = "true", Environment = var.environment }, var.tags)
}

# Stores the QR code images the API generates
module "qr_bucket" {
  source  = "terraform-aws-modules/s3-bucket/aws"
  version = "~> 5.0"

  bucket        = var.qr_bucket_name
  force_destroy = true

  # Browsers load the images straight from S3, so make qr_codes/ publicly readable
  block_public_policy     = false
  restrict_public_buckets = false

  attach_policy = true
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "PublicRead"
      Effect    = "Allow"
      Principal = "*"
      Action    = "s3:GetObject"
      Resource  = "arn:aws:s3:::${var.qr_bucket_name}/qr_codes/*"
    }]
  })

  tags = merge({ Terraform = "true", Environment = var.environment }, var.tags)
}

# Lets the API pods upload QR codes without any access keys
module "api_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts"
  version = "~> 6.0"

  name            = "${var.cluster_name}-api"
  use_name_prefix = false # fixed name, because k8s/api.yaml refers to it

  permissions = {
    UploadQrCodes = {
      actions   = ["s3:PutObject"]
      resources = ["arn:aws:s3:::${var.qr_bucket_name}/qr_codes/*"]
    }
  }

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["qr-code:api"] # namespace:service account in k8s/api.yaml
    }
  }

  tags = merge({ Terraform = "true", Environment = var.environment }, var.tags)
}
