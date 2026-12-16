# =====================================================================
# Step 15a: Secrets Manager: the locked safe
#
# The app gets a secret (think: a database password or API key) without it
# ever appearing in code, in the image, in the task definition, or even in
# Terraform's state file.
# =====================================================================

# "Ephemeral" = Terraform generates this value during the run and then forgets it.
# It is never written to the state file in S3.
ephemeral "random_password" "app" {
  length  = 32
  special = false
}

resource "aws_secretsmanager_secret" "app" {
  #checkov:skip=CKV_AWS_149:Lab uses AWS-managed encryption; customer-managed KMS keys (~$1/key/month) planned for prod
  #checkov:skip=CKV2_AWS_57:Rotation is manual (secret_string_wo_version); automatic rotation Lambda planned for prod
  name                    = "${local.name}/app-secret"
  description             = "Example application secret, injected into Fargate tasks at startup"
  recovery_window_in_days = 0 # lab: delete immediately on destroy. Production: 7–30 days to recover mistakes.
}

resource "aws_secretsmanager_secret_version" "app" {
  secret_id = aws_secretsmanager_secret.app.id

  # "wo" = write-only: sent to AWS, never stored in Terraform state.
  secret_string_wo = ephemeral.random_password.app.result
  # Bump this number to make Terraform write a new random value (a manual rotation).
  secret_string_wo_version = 1
}

# Least privilege: ECS's execution role may read THIS one secret, nothing else.
data "aws_iam_policy_document" "read_app_secret" {
  statement {
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_secretsmanager_secret.app.arn]
  }
}

resource "aws_iam_role_policy" "task_execution_read_secret" {
  name   = "read-app-secret"
  role   = aws_iam_role.task_execution.id
  policy = data.aws_iam_policy_document.read_app_secret.json
}
