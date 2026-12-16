# =====================================================================
# Step 14b: Run the app on ECS Fargate behind a load balancer
#
#   Internet --80--> [ALB in PUBLIC subnets] --3000--> [Fargate tasks in PRIVATE subnets]
#                                                         |
#                                     443 --> VPC endpoints (ECR, logs, secrets) + S3
#
# Security groups are chained: each layer only accepts traffic from the layer
# in front of it, and the app can only send traffic to AWS service endpoints.
# =====================================================================

data "aws_prefix_list" "s3" {
  name = "com.amazonaws.${var.region}.s3" # the IP ranges behind the S3 gateway endpoint
}

# ---------- Security group: load balancer (front desk) ----------
resource "aws_security_group" "alb" {
  name        = "${local.name}-alb"
  description = "Public HTTP into the load balancer; out only to the app"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${local.name}-alb" }
}

# Lab trade-off: HTTP on port 80. HTTPS (443) needs a domain name + ACM certificate.
resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  #checkov:skip=CKV_AWS_260:Public web entry point on port 80 by design; Known gap: no domain/ACM certificate in the lab, so HTTP only. HTTPS is the documented next step
  security_group_id = aws_security_group.alb.id
  description       = "HTTP from the internet"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "alb_to_app" {
  security_group_id            = aws_security_group.alb.id
  description                  = "Forward requests to the app only"
  ip_protocol                  = "tcp"
  from_port                    = 3000
  to_port                      = 3000
  referenced_security_group_id = aws_security_group.app.id
}

# ---------- Security group: app (back room) ----------
resource "aws_security_group" "app" {
  name        = "${local.name}-app"
  description = "App tasks: in only from the ALB; out only to AWS service endpoints"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${local.name}-app" }
}

resource "aws_vpc_security_group_ingress_rule" "app_from_alb" {
  security_group_id            = aws_security_group.app.id
  description                  = "Only the load balancer may reach the app"
  ip_protocol                  = "tcp"
  from_port                    = 3000
  to_port                      = 3000
  referenced_security_group_id = aws_security_group.alb.id
}

resource "aws_vpc_security_group_egress_rule" "app_to_endpoints" {
  security_group_id = aws_security_group.app.id
  description       = "HTTPS to the interface endpoints (ECR, logs, secrets) inside the VPC"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = aws_vpc.main.cidr_block
}

resource "aws_vpc_security_group_egress_rule" "app_to_s3" {
  security_group_id = aws_security_group.app.id
  description       = "HTTPS to S3 through the gateway endpoint (ECR image layers)"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  prefix_list_id    = data.aws_prefix_list.s3.id
}

# ---------- Load balancer (front desk) ----------
resource "aws_lb" "app" {
  #checkov:skip=CKV_AWS_150:Lab: deletion protection off so terraform destroy works; on in prod
  #checkov:skip=CKV_AWS_91:WAF already logs every request to CloudWatch; ALB access logs to S3 planned for prod
  #checkov:skip=CKV2_AWS_20:Known gap: no domain/ACM certificate in the lab, so HTTP only. HTTPS is the documented next step
  #checkov:skip=CKV2_AWS_76:Log4j is covered by AWSManagedRulesKnownBadInputsRuleSet. This check also wants AnonymousIpList, which blocks hosting-provider IPs and would block our own Jenkins smoke test from EC2
  name               = "${local.name}-alb"
  load_balancer_type = "application"
  internal           = false
  subnets            = aws_subnet.public[*].id
  security_groups    = [aws_security_group.alb.id]

  drop_invalid_header_fields = true  # rejects malformed headers (request smuggling defense; Security Hub ELB.4)
  enable_deletion_protection = false # lab convenience; true in production

  tags = { Name = "${local.name}-alb" }
}

resource "aws_lb_target_group" "app" {
  #checkov:skip=CKV_AWS_378:ALB to task traffic stays inside the private VPC; end-to-end TLS planned with HTTPS
  name                 = "${local.name}-app"
  port                 = 3000
  protocol             = "HTTP"
  target_type          = "ip" # Fargate tasks register by their private IP
  vpc_id               = aws_vpc.main.id
  deregistration_delay = 30

  health_check {
    path                = "/health"
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "http" {
  #checkov:skip=CKV_AWS_2:Known gap: no domain/ACM certificate in the lab, so HTTP only. HTTPS is the documented next step
  #checkov:skip=CKV_AWS_103:Known gap: no domain/ACM certificate in the lab, so HTTP only. HTTPS is the documented next step
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}

# ---------- ECS cluster + logs ----------
resource "aws_ecs_cluster" "main" {
  #checkov:skip=CKV_AWS_65:Container Insights adds CloudWatch cost; app logs and ALB health checks used in the lab
  name = "${local.name}-cluster"
}

resource "aws_cloudwatch_log_group" "app" {
  #checkov:skip=CKV_AWS_158:Lab uses AWS-managed encryption; customer-managed KMS keys (~$1/key/month) planned for prod
  name              = "/ecs/${local.name}-app"
  retention_in_days = 365
}

# ---------- IAM roles ----------
# Execution role: what ECS itself uses to START the task (pull the image, write logs, read secrets).
# Task role: what the APP uses while running. Empty for now = the app can't call any AWS API.
data "aws_iam_policy_document" "ecs_tasks_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "task_execution" {
  name               = "${local.name}-task-execution"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume.json
}

resource "aws_iam_role_policy_attachment" "task_execution" {
  role       = aws_iam_role.task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role" "task" {
  name               = "${local.name}-task"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume.json
}

# ---------- Task definition: the recipe for one copy of the app ----------
resource "aws_ecs_task_definition" "app" {
  family                   = "${local.name}-app"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256 # 0.25 vCPU
  memory                   = 512 # 0.5 GB
  execution_role_arn       = aws_iam_role.task_execution.arn
  task_role_arn            = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "ARM64" # Graviton: matches the image built on the Mac, ~20% cheaper
  }

  container_definitions = jsonencode([
    {
      name                   = "app"
      image                  = "${aws_ecr_repository.app.repository_url}:${var.app_image_tag}"
      essential              = true
      readonlyRootFilesystem = true # nothing (including an attacker) can write to the container's disk
      portMappings           = [{ containerPort = 3000, protocol = "tcp" }]
      environment            = [{ name = "APP_VERSION", value = var.app_image_tag }]
      # Secret injected at startup by ECS from Secrets Manager. The task definition
      # only holds the secret's ARN (its address), never the value itself.
      secrets = [{ name = "APP_SECRET", valueFrom = aws_secretsmanager_secret.app.arn }]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.app.name
          awslogs-region        = var.region
          awslogs-stream-prefix = "app"
        }
      }
    }
  ])
}

# ---------- Service: keeps N copies running and registers them with the ALB ----------
resource "aws_ecs_service" "app" {
  name            = "${local.name}-app"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = var.app_desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.app.id]
    assign_public_ip = false # never reachable directly from the internet
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = "app"
    container_port   = 3000
  }

  # If a new version fails its health checks, ECS stops the rollout and rolls back automatically.
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  health_check_grace_period_seconds = 30

  depends_on = [aws_lb_listener.http]
}

# DEMO ONLY: opens SSH to the whole internet. Checkov should block this.
resource "aws_vpc_security_group_ingress_rule" "demo_bad_ssh" {
  security_group_id = aws_security_group.app.id
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = "0.0.0.0/0"
}
