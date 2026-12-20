vpc_name = "my-vpc"
vpc_cidr = "10.0.0.0/16"

azs             = ["us-east-1a", "us-east-1b"]
private_subnets = ["10.0.1.0/24", "10.0.2.0/24"]
public_subnets  = ["10.0.101.0/24", "10.0.102.0/24"]

aws_region          = "us-east-1"
cluster_name        = "qr-code-cluster"
kubernetes_version  = "1.37"
node_instance_types = ["m7i-flex.large"]
node_min_size       = 1
node_max_size       = 3
node_desired_size   = 2

enable_nat_gateway = true

environment = "dev"

tags = {}

frontend_bucket_name = "qr-code-frontend-997229934832"
qr_bucket_name       = "qr-code-images-997229934832"
api_repository_name  = "qr-code-api"
