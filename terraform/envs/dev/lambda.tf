data "aws_iam_policy_document" "lambda_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "security_group_remediation" {
  name               = "sfp-security-group-remediation-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

resource "aws_iam_role_policy_attachment" "lambda_basic_execution" {
  role       = aws_iam_role.security_group_remediation.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_lambda_function" "security_group_remediation" {
  function_name = "sfp-security-group-remediation"
  role          = aws_iam_role.security_group_remediation.arn
  handler       = "security_group_remediation.lambda_handler"
  runtime       = "python3.12"
  timeout       = 30
environment {
  variables = {
    SNS_TOPIC_ARN = aws_sns_topic.security_alerts.arn
  }
}
  filename         = "${path.module}/../../../lambda/security_group_remediation.zip"
  source_code_hash = filebase64sha256("${path.module}/../../../lambda/security_group_remediation.zip")

  depends_on = [
    aws_iam_role_policy_attachment.lambda_basic_execution
  ]

  tags = {
    Project   = "secure-fargate-platform"
    ManagedBy = "Terraform"
  }
}

resource "aws_cloudwatch_event_target" "security_group_lambda" {
  rule      = aws_cloudwatch_event_rule.security_group_changes.name
  target_id = "sfp-security-group-remediation"
  arn       = aws_lambda_function.security_group_remediation.arn
}

resource "aws_lambda_permission" "allow_eventbridge" {
  statement_id  = "AllowExecutionFromEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.security_group_remediation.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.security_group_changes.arn
}
# SNS security alert topic
resource "aws_sns_topic" "security_alerts" {
  name = "sfp-security-alerts"

  tags = {
    Project   = "secure-fargate-platform"
    ManagedBy = "Terraform"
  }
}

# Email subscription for security alerts
resource "aws_sns_topic_subscription" "security_alerts_email" {
  topic_arn = aws_sns_topic.security_alerts.arn
  protocol  = "email"
  endpoint  = "Jones.JaJuan884@gmail.com"
}

# Allow Lambda to publish security alerts
resource "aws_iam_role_policy" "lambda_sns_publish" {
  name = "sfp-lambda-sns-publish"
  role = aws_iam_role.security_group_remediation.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["sns:Publish"]
      Resource = aws_sns_topic.security_alerts.arn
    }]
  })
}
