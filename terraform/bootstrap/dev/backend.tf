# Separate state file from the main dev stack. This stack is applied by a HUMAN only,
# never by the pipeline, because it controls the pipeline's own permissions.
terraform {
  backend "s3" {
    bucket       = "jjones-tfstate-dev-905360293380"
    key          = "secure-fargate-platform/bootstrap-dev/terraform.tfstate"
    region       = "us-east-1"
    profile      = "dev-admin"
    encrypt      = true
    use_lockfile = true
  }
}
