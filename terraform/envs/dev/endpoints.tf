# =====================================================================
# Step 12: VPC endpoints: private hallways to AWS services
#
# The private subnets have NO internet route. But Fargate still needs to:
#   - pull container images from ECR      -> ecr.api + ecr.dkr + S3
#   - send app logs to CloudWatch         -> logs
#   - read secrets (Step 15)              -> secretsmanager
# Endpoints let it reach those AWS services over AWS's private network,
# without ever touching the internet (and without a NAT gateway).
# =====================================================================

locals {
  interface_services = ["ecr.api", "ecr.dkr", "logs", "secretsmanager"]
}

# ---------- Security group for the endpoints ----------
# Only HTTPS (443), and only from inside this VPC.
resource "aws_security_group" "endpoints" {
  name        = "${local.name}-vpc-endpoints"
  description = "HTTPS from inside the VPC to AWS service endpoints"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${local.name}-vpc-endpoints" }
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_https" {
  security_group_id = aws_security_group.endpoints.id
  description       = "HTTPS from inside the VPC"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = aws_vpc.main.cidr_block
}

# ---------- Interface endpoints (cost money while they exist) ----------
# Lab trade-off: placed in ONE private subnet to halve the cost.
# In production you'd put them in every AZ so an AZ outage can't cut off AWS access.
resource "aws_vpc_endpoint" "interface" {
  for_each = var.enable_interface_endpoints ? toset(local.interface_services) : toset([])

  vpc_id              = aws_vpc.main.id
  service_name        = "com.amazonaws.${var.region}.${each.value}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.private[0].id]
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true # apps use the normal AWS addresses, which now resolve privately

  tags = { Name = "${local.name}-${replace(each.value, ".", "-")}" }
}

# ---------- S3 gateway endpoint (free) ----------
# ECR stores image layers in S3, so Fargate needs S3 too. Gateway endpoints
# work by adding a route to the private route table, and they don't cost anything.
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]

  tags = { Name = "${local.name}-s3-gateway" }
}
