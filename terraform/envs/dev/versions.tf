# Which Terraform and AWS provider versions this code expects.
# Pinning versions means the same code builds the same thing next month.
terraform {
  required_version = ">= 1.11" # 1.10+: S3-native state locking. 1.11+: write-only attributes (secrets kept out of state)

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7" # 3.7+ supports ephemeral random_password
    }
  }
}
