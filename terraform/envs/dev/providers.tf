provider "aws" {
  region  = var.region
  profile = var.aws_profile

  # Every resource Terraform creates gets these tags automatically,
  # so anyone can see what it belongs to and that it's managed by code.
  default_tags {
    tags = {
      Project     = "secure-fargate-platform"
      Environment = "dev"
      ManagedBy   = "terraform"
      Owner       = "jjones"
    }
  }
}
