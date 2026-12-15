output "ci_image_push_role_arn" {
  value = aws_iam_role.ci_image_push.arn
}

output "deployer_role_arn" {
  value = aws_iam_role.deployer.arn
}
