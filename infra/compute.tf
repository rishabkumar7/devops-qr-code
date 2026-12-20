module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = var.cluster_name
  kubernetes_version = var.kubernetes_version

  # Lets you reach the cluster from your laptop and makes you an admin
  endpoint_public_access                   = true
  enable_cluster_creator_admin_permissions = true

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets # worker nodes go in the private subnets

  addons = {
    coredns                = {}
    kube-proxy             = {}
    vpc-cni                = { before_compute = true }
    eks-pod-identity-agent = { before_compute = true }
  }

  eks_managed_node_groups = {
    default = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = var.node_instance_types
      min_size       = var.node_min_size
      max_size       = var.node_max_size
      desired_size   = var.node_desired_size
    }
  }

  tags = merge({ Terraform = "true", Environment = var.environment }, var.tags)
}

# Installs the AWS Load Balancer Controller, which creates AWS load balancers
# for your Kubernetes Ingresses and Services
module "eks_blueprints_addons" {
  source  = "aws-ia/eks-blueprints-addons/aws"
  version = "~> 1.25"

  cluster_name      = module.eks.cluster_name
  cluster_endpoint  = module.eks.cluster_endpoint
  cluster_version   = module.eks.cluster_version
  oidc_provider_arn = module.eks.oidc_provider_arn

  # Wait for the worker nodes, so the controller has somewhere to run
  create_delay_dependencies = [for group in module.eks.eks_managed_node_groups : group.node_group_arn]

  observability_tag = null # turns off the module's usage telemetry

  enable_aws_load_balancer_controller = true

  aws_load_balancer_controller = {
    wait = true # only finish once the controller is running

    # Set directly because pods can't look these up from the node
    set = [
      {
        name  = "vpcId"
        value = module.vpc.vpc_id
      },
      {
        name  = "region"
        value = var.aws_region
      }
    ]
  }

  tags = merge({ Terraform = "true", Environment = var.environment }, var.tags)
}
