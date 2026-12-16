# =====================================================================
# Step 11: VPC (the building's shell) with public and private rooms
#
#   Internet
#      |
#   [Internet Gateway]              the building's front entrance
#      |
#   PUBLIC subnets  (2 AZs)         lobby: only the load balancer lives here
#      |
#   PRIVATE subnets (2 AZs)         back rooms: Fargate tasks, no internet route
# =====================================================================

locals {
  name = "sfp-dev"                    # sfp = secure-fargate-platform
  azs  = ["us-east-1a", "us-east-1b"] # two Availability Zones = two separate data centers
}

data "aws_caller_identity" "current" {}

# ---------- The VPC: your private network in AWS ----------
resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16" # 65,536 private IP addresses to carve into subnets
  enable_dns_support   = true
  enable_dns_hostnames = true # needed later for private VPC endpoints (Step 12)

  tags = { Name = "${local.name}-vpc" }
}

# ---------- Public subnets: the lobby ----------
resource "aws_subnet" "public" {
  count                   = length(local.azs)
  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(aws_vpc.main.cidr_block, 8, count.index) # 10.0.0.0/24, 10.0.1.0/24
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = false # nothing gets a public IP automatically, even here

  tags = { Name = "${local.name}-public-${local.azs[count.index]}", Tier = "public" }
}

# ---------- Private subnets: the back rooms ----------
resource "aws_subnet" "private" {
  count             = length(local.azs)
  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(aws_vpc.main.cidr_block, 8, count.index + 10) # 10.0.10.0/24, 10.0.11.0/24
  availability_zone = local.azs[count.index]

  tags = { Name = "${local.name}-private-${local.azs[count.index]}", Tier = "private" }
}

# ---------- Internet Gateway: the front entrance ----------
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "${local.name}-igw" }
}

# ---------- Route tables: the signs that say where each hallway goes ----------
# Public: traffic for the internet (0.0.0.0/0) goes out the front entrance
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = { Name = "${local.name}-public-rt" }
}

resource "aws_route_table_association" "public" {
  count          = length(local.azs)
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# Private: NO internet route at all. Back rooms can only talk inside the VPC
# (and to AWS services through private endpoints in Step 12).
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "${local.name}-private-rt" }
}

resource "aws_route_table_association" "private" {
  count          = length(local.azs)
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

# ---------- Lock down the default security group ----------
# Every VPC comes with a "default" security group that allows traffic between
# its members. Taking control of it with no rules means it allows NOTHING.
# (This also satisfies Security Hub control EC2.2.)
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "${local.name}-default-sg-locked" }
}

# ---------- VPC Flow Logs: a camera on the network itself ----------
# Records every connection attempt (accepted and rejected) into CloudWatch Logs.
# (This satisfies Security Hub control EC2.6.)
resource "aws_cloudwatch_log_group" "flow_logs" {
  #checkov:skip=CKV_AWS_158:Lab uses AWS-managed encryption; customer-managed KMS keys (~$1/key/month) planned for prod
  name              = "/vpc/${local.name}/flow-logs"
  retention_in_days = 365 # keep one year (cheap at lab volume), then delete automatically
}

data "aws_iam_policy_document" "flow_logs_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["vpc-flow-logs.amazonaws.com"]
    }
    # Only flow logs from THIS account may use the role (prevents "confused deputy" misuse)
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "flow_logs" {
  name               = "${local.name}-vpc-flow-logs"
  assume_role_policy = data.aws_iam_policy_document.flow_logs_assume.json
}

# Least privilege: the role can only write to THIS log group
data "aws_iam_policy_document" "flow_logs_write" {
  statement {
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]
    resources = ["${aws_cloudwatch_log_group.flow_logs.arn}:*"]
  }
  statement {
    actions   = ["logs:DescribeLogGroups"]
    resources = ["*"] # this read-only action doesn't support narrower resources
  }
}

resource "aws_iam_role_policy" "flow_logs" {
  name   = "write-flow-logs"
  role   = aws_iam_role.flow_logs.id
  policy = data.aws_iam_policy_document.flow_logs_write.json
}

resource "aws_flow_log" "main" {
  vpc_id          = aws_vpc.main.id
  traffic_type    = "ALL"
  iam_role_arn    = aws_iam_role.flow_logs.arn
  log_destination = aws_cloudwatch_log_group.flow_logs.arn

  tags = { Name = "${local.name}-flow-logs" }
}
