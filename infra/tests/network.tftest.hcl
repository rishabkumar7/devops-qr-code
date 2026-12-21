# Checks the VPC layout that EKS and its load balancers rely on.
#
# Real AWS provider with fake keys: plans are worked out locally, so these tests
# need no AWS login and create nothing.
provider "aws" {
  region                      = "us-east-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

mock_provider "helm" {}

# The cluster has its own test file, so stand in for it here
override_module {
  target = module.eks
  outputs = {
    cluster_name                       = "qr-code-cluster"
    cluster_version                    = "1.37"
    cluster_endpoint                   = "https://example.com"
    cluster_certificate_authority_data = "dGVzdA=="
    oidc_provider_arn                  = "arn:aws:iam::997229934832:oidc-provider/example.com"
    eks_managed_node_groups            = {}
  }
}

override_module {
  target = module.eks_blueprints_addons
}

override_data {
  target = module.api_ecr.data.aws_caller_identity.current
  values = { account_id = "997229934832" }
}

override_data {
  target = module.frontend_bucket.data.aws_caller_identity.current[0]
  values = { account_id = "997229934832" }
}

override_data {
  target = module.qr_bucket.data.aws_caller_identity.current[0]
  values = { account_id = "997229934832" }
}

run "one_public_and_private_subnet_per_zone" {
  command = plan

  assert {
    condition     = toset(module.vpc.public_subnet_objects[*].availability_zone) == toset(var.azs) && length(module.vpc.public_subnet_objects) == length(var.azs)
    error_message = "Every availability zone needs exactly one public subnet."
  }

  assert {
    condition     = toset(module.vpc.private_subnet_objects[*].availability_zone) == toset(var.azs) && length(module.vpc.private_subnet_objects) == length(var.azs)
    error_message = "Every availability zone needs exactly one private subnet."
  }

  assert {
    condition     = length(var.azs) >= 2
    error_message = "EKS needs subnets in at least two availability zones."
  }
}

run "load_balancers_can_find_public_subnets" {
  command = plan

  assert {
    condition     = alltrue([for s in module.vpc.public_subnet_objects : lookup(s.tags, "kubernetes.io/role/elb", "") == "1"])
    error_message = "Public subnets need the tag kubernetes.io/role/elb = 1, or the API gets no load balancer."
  }

  assert {
    condition     = alltrue([for s in module.vpc.private_subnet_objects : !contains(keys(s.tags), "kubernetes.io/role/elb")])
    error_message = "Private subnets must not have the public load balancer tag."
  }
}

run "private_subnets_reach_the_internet_through_one_nat_gateway" {
  command = plan

  assert {
    condition     = length(module.vpc.natgw_ids) == 1
    error_message = "There should be exactly one NAT gateway: nodes need it to pull images, and each one costs money."
  }

  assert {
    condition     = alltrue([for s in module.vpc.private_subnet_objects : s.map_public_ip_on_launch != true])
    error_message = "Machines in private subnets must not get public IP addresses."
  }
}
