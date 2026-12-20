# Public website bucket for the built front-end files
module "frontend_bucket" {
  source  = "terraform-aws-modules/s3-bucket/aws"
  version = "~> 5.0"

  bucket        = var.frontend_bucket_name
  force_destroy = true # lets terraform destroy delete the bucket even with files in it

  website = {
    index_document = "index.html"
    error_document = "404.html"
  }

  # New buckets block public policies, so allow one on this bucket
  block_public_policy     = false
  restrict_public_buckets = false

  # Anyone can read the files, but not list, upload or delete them
  attach_policy = true
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "PublicRead"
      Effect    = "Allow"
      Principal = "*"
      Action    = "s3:GetObject"
      Resource  = "arn:aws:s3:::${var.frontend_bucket_name}/*"
    }]
  })

  tags = merge({ Terraform = "true", Environment = var.environment }, var.tags)
}
