# =====================================================================
# Step 15b: AWS WAF: the guard at the front desk
#
# Inspects every request BEFORE it reaches the load balancer's targets and
# blocks common attacks. Rules are AWS-managed, so AWS keeps them updated.
# =====================================================================

resource "aws_wafv2_web_acl" "app" {
  name        = "${local.name}-web-acl"
  description = "Protects the app load balancer"
  scope       = "REGIONAL" # REGIONAL = for an ALB. (CLOUDFRONT would be for a CDN.)

  default_action {
    allow {} # allow anything that no rule blocks
  }

  # 1) Block IPs AWS has identified as malicious (bots, scanners, known attackers)
  rule {
    name     = "aws-ip-reputation"
    priority = 0
    override_action {
      none {}
    }
    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesAmazonIpReputationList"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "aws-ip-reputation"
      sampled_requests_enabled   = true
    }
  }

  # 2) Core rule set: common web attacks (OWASP Top 10 style), e.g. cross-site scripting, bad paths
  rule {
    name     = "aws-common"
    priority = 1
    override_action {
      none {}
    }
    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesCommonRuleSet"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "aws-common"
      sampled_requests_enabled   = true
    }
  }

  # 3) Known bad inputs: patterns from known exploits (e.g. Log4Shell)
  rule {
    name     = "aws-known-bad-inputs"
    priority = 2
    override_action {
      none {}
    }
    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesKnownBadInputsRuleSet"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "aws-known-bad-inputs"
      sampled_requests_enabled   = true
    }
  }

  # 4) SQL injection protection
  rule {
    name     = "aws-sqli"
    priority = 3
    override_action {
      none {}
    }
    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesSQLiRuleSet"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "aws-sqli"
      sampled_requests_enabled   = true
    }
  }

  # 5) Rate limit: block any single IP sending more than 300 requests per 5 minutes
  rule {
    name     = "rate-limit-per-ip"
    priority = 4
    action {
      block {}
    }
    statement {
      rate_based_statement {
        limit              = 300
        aggregate_key_type = "IP"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "rate-limit-per-ip"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${local.name}-web-acl"
    sampled_requests_enabled   = true
  }
}

# Put the guard at the front desk: attach the web ACL to the load balancer
resource "aws_wafv2_web_acl_association" "app" {
  resource_arn = aws_lb.app.arn
  web_acl_arn  = aws_wafv2_web_acl.app.arn
}

# Log every request WAF evaluates (allowed and blocked). The name MUST start with "aws-waf-logs-".
resource "aws_cloudwatch_log_group" "waf" {
  #checkov:skip=CKV_AWS_158:Lab uses AWS-managed encryption; customer-managed KMS keys (~$1/key/month) planned for prod
  name              = "aws-waf-logs-${local.name}"
  retention_in_days = 365
}

resource "aws_wafv2_web_acl_logging_configuration" "app" {
  resource_arn            = aws_wafv2_web_acl.app.arn
  log_destination_configs = [aws_cloudwatch_log_group.waf.arn]
}
