# Where Terraform keeps its "memory" (the state file) of what it has built.
# Stored in S3 instead of on the laptop so it's backed up, versioned and encrypted,
# and locked so two runs (you and Jenkins) can't change things at the same time.
# Credentials come from the AWS_PROFILE environment variable:
#   laptop  -> export AWS_PROFILE=dev-admin   (Identity Center)
#   Jenkins -> AWS_PROFILE=sfp-deployer      (borrowed deploy role)
terraform {
  backend "s3" {
    bucket       = "jjones-tfstate-dev-905360293380"
    key          = "secure-fargate-platform/dev/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true # S3-native lock file
  }
}
