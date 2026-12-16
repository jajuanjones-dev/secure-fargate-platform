# =====================================================================
# Step 16: Jenkins server: the loading dock
#
# Design:
#   - EC2 (Graviton t4g.medium) in a PUBLIC subnet so it can reach GitHub,
#     plugin downloads and AWS APIs over the internet gateway (no NAT cost)...
#   - ...but with ZERO inbound ports open. No SSH (22), no Jenkins UI (8080).
#   - You reach it through AWS Systems Manager Session Manager (port forwarding):
#     no keys, no open ports, and every session is logged.
#   - Jenkins POLLS GitHub for changes instead of receiving webhooks,
#     because nothing on the internet can reach it.
#   - Its IAM role has no deploy permissions yet. Step 17 adds narrowly
#     scoped roles it can assume.
# =====================================================================

# Latest Amazon Linux 2023 image for ARM (looked up from AWS's public parameter)
data "aws_ssm_parameter" "al2023_arm64" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

# ---------- Security group: no inbound at all ----------
resource "aws_security_group" "jenkins" {
  name        = "${local.name}-jenkins"
  description = "Jenkins: no inbound ports; outbound HTTPS and HTTP only"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${local.name}-jenkins" }
}

resource "aws_vpc_security_group_egress_rule" "jenkins_https" {
  security_group_id = aws_security_group.jenkins.id
  description       = "HTTPS out: GitHub, plugins, packages, AWS APIs, Session Manager"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "jenkins_http" {
  security_group_id = aws_security_group.jenkins.id
  description       = "HTTP out: some package mirrors redirect over HTTP"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------- IAM: the instance's own badge ----------
data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "jenkins" {
  name               = "${local.name}-jenkins"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

# Lets Session Manager manage the instance (this is what replaces SSH)
resource "aws_iam_role_policy_attachment" "jenkins_ssm" {
  role       = aws_iam_role.jenkins.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "jenkins" {
  name = "${local.name}-jenkins"
  role = aws_iam_role.jenkins.name
}

# ---------- The server ----------
resource "aws_instance" "jenkins" {
  #checkov:skip=CKV_AWS_88:Public IP is outbound-only: the security group allows NO inbound traffic; access is via Session Manager. Avoids NAT gateway cost
  #checkov:skip=CKV_AWS_135:t4g instances are EBS-optimized by default; setting it explicitly could force a stop/start of the running Jenkins server
  #checkov:skip=CKV_AWS_126:Detailed (1-minute) monitoring adds cost; 5-minute metrics are enough for a lab CI server
  ami                         = data.aws_ssm_parameter.al2023_arm64.value
  instance_type               = "t4g.medium" # 2 vCPU / 4 GB, Graviton (ARM): builds arm64 images natively
  subnet_id                   = aws_subnet.public[0].id
  vpc_security_group_ids      = [aws_security_group.jenkins.id]
  iam_instance_profile        = aws_iam_instance_profile.jenkins.name
  associate_public_ip_address = true # outbound internet only; the security group allows no inbound

  # IMDSv2 only: blocks a classic credential-theft technique (Security Hub EC2.8)
  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
    encrypted   = true # Jenkins stores credentials and build history on this disk
  }

  user_data = <<-SCRIPT
    #!/bin/bash
    set -euxo pipefail
    dnf update -y
    # Java (Jenkins runs on it), git, Docker (to build images)
    dnf install -y java-21-amazon-corretto-headless git docker dnf-plugins-core
    systemctl enable --now docker
    # Jenkins LTS from the official repository
    curl -fsSL -o /etc/yum.repos.d/jenkins.repo https://pkg.jenkins.io/redhat-stable/jenkins.repo
    rpm --import https://pkg.jenkins.io/redhat-stable/jenkins.io-2023.key
    dnf install -y jenkins
    usermod -aG docker jenkins
    # Terraform from HashiCorp's official repository
    dnf config-manager --add-repo https://rpm.releases.hashicorp.com/AmazonLinux/hashicorp.repo
    dnf install -y terraform
    systemctl enable --now jenkins
  SCRIPT

  # Changing the script later shouldn't rebuild the server (and wipe Jenkins' data)
  lifecycle {
    ignore_changes = [user_data, ami]
  }

  tags = { Name = "${local.name}-jenkins" }
}
