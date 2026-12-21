bucket       = "qr-code-state-bucket" # created by infra/bootstrap
key          = "infrastructure/terraform.tfstate"
region       = "us-east-1"
use_lockfile = true
encrypt      = true
