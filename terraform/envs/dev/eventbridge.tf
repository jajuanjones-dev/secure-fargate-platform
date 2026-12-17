# Detect inbound security group rule changes recorded by CloudTrail.

resource "aws_cloudwatch_event_rule" "security_group_changes" {
  name        = "sfp-security-group-changes"
  description = "Detect inbound EC2 security group rule changes."

  event_pattern = jsonencode({
    source        = ["aws.ec2"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = {
      eventSource = ["ec2.amazonaws.com"]
      eventName   = ["AuthorizeSecurityGroupIngress"]
    }
  })

  tags = {
    Project   = "secure-fargate-platform"
    ManagedBy = "Terraform"
  }
}
