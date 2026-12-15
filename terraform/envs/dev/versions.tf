# Which Terraform and AWS provider versions this code expects.
# Pinning versions means the same code builds the same thing next month.
terraform {
  required_version = ">= 1.10" # 1.10+ supports S3-native state locking (no DynamoDB table needed)

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}
