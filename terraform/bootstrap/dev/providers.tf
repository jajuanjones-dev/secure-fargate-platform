provider "aws" {
  region  = "us-east-1"
  profile = "dev-admin"

  default_tags {
    tags = {
      Project     = "secure-fargate-platform"
      Environment = "dev"
      ManagedBy   = "terraform-bootstrap"
      Owner       = "jjones"
    }
  }
}
