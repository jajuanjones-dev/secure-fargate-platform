# =====================================================================
# Step 17: Deploy roles: the badges Jenkins borrows
#
#   Jenkins EC2 role (Session Manager only)
#        |  sts:AssumeRole (temporary credentials, ~1 hour)
#        +--> sfp-dev-ci-image-push : push images to ONE ECR repo, nothing else
#        +--> sfp-dev-deployer      : run Terraform for the dev app stack
#
# Why a separate "bootstrap" stack: the pipeline must never be able to change
# its OWN permissions. These roles are applied by a human, and the deployer
# is explicitly denied from touching them or the Jenkins role.
# =====================================================================

data "aws_caller_identity" "current" {}

locals {
  account_id   = data.aws_caller_identity.current.account_id
  jenkins_role = "arn:aws:iam::${local.account_id}:role/sfp-dev-jenkins"
  ecr_repo_arn = "arn:aws:ecr:us-east-1:${local.account_id}:repository/sfp-app"
  # Roles the deployer must never modify (prevents the pipeline escalating its own access)
  protected_roles = [
    local.jenkins_role,
    "arn:aws:iam::${local.account_id}:role/sfp-dev-deployer",
    "arn:aws:iam::${local.account_id}:role/sfp-dev-ci-image-push",
  ]
}

# Only the Jenkins server's role may borrow these badges
data "aws_iam_policy_document" "trust_jenkins" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "AWS"
      identifiers = [local.jenkins_role]
    }
  }
}

# ---------- Badge 1: push images to ECR ----------
resource "aws_iam_role" "ci_image_push" {
  name                 = "sfp-dev-ci-image-push"
  assume_role_policy   = data.aws_iam_policy_document.trust_jenkins.json
  max_session_duration = 3600 # credentials expire after 1 hour
}

data "aws_iam_policy_document" "ci_image_push" {
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"] # this one action only works on "*"
    resources = ["*"]
  }
  statement {
    sid = "PushAndReadScanForOneRepo"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
      "ecr:BatchGetImage",
      "ecr:DescribeImages",
      "ecr:DescribeImageScanFindings",
      "ecr:GetDownloadUrlForLayer",
    ]
    resources = [local.ecr_repo_arn]
  }
}

resource "aws_iam_role_policy" "ci_image_push" {
  name   = "push-to-sfp-app"
  role   = aws_iam_role.ci_image_push.id
  policy = data.aws_iam_policy_document.ci_image_push.json
}

# ---------- Badge 2: deploy the dev app stack with Terraform ----------
resource "aws_iam_role" "deployer" {
  name                 = "sfp-dev-deployer"
  assume_role_policy   = data.aws_iam_policy_document.trust_jenkins.json
  max_session_duration = 3600
}

# Broad service permissions (EC2/VPC, ECS, ELB, WAF, logs, S3 state, secrets...).
# PowerUserAccess deliberately EXCLUDES IAM and Organizations.
resource "aws_iam_role_policy_attachment" "deployer_poweruser" {
  role       = aws_iam_role.deployer.name
  policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

data "aws_iam_policy_document" "deployer_iam" {
  # Read any IAM info (Terraform needs this to plan)
  statement {
    sid       = "IamRead"
    actions   = ["iam:Get*", "iam:List*"]
    resources = ["*"]
  }

  # Manage only this project's roles and instance profiles (names starting sfp-dev-)
  statement {
    sid = "ManageProjectRoles"
    actions = [
      "iam:CreateRole", "iam:DeleteRole", "iam:UpdateRole", "iam:UpdateAssumeRolePolicy",
      "iam:TagRole", "iam:UntagRole",
      "iam:PutRolePolicy", "iam:DeleteRolePolicy",
      "iam:CreateInstanceProfile", "iam:DeleteInstanceProfile",
      "iam:AddRoleToInstanceProfile", "iam:RemoveRoleFromInstanceProfile",
      "iam:TagInstanceProfile", "iam:UntagInstanceProfile",
    ]
    resources = [
      "arn:aws:iam::${local.account_id}:role/sfp-dev-*",
      "arn:aws:iam::${local.account_id}:instance-profile/sfp-dev-*",
    ]
  }

  # Attach managed policies, but ONLY the two this stack uses. Blocks e.g. attaching AdministratorAccess.
  statement {
    sid       = "AttachOnlyApprovedManagedPolicies"
    actions   = ["iam:AttachRolePolicy", "iam:DetachRolePolicy"]
    resources = ["arn:aws:iam::${local.account_id}:role/sfp-dev-*"]
    condition {
      test     = "ArnEquals"
      variable = "iam:PolicyARN"
      values = [
        "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy",
        "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore",
      ]
    }
  }

  # Hand project roles only to the services that use them
  statement {
    sid       = "PassProjectRolesToApprovedServices"
    actions   = ["iam:PassRole"]
    resources = ["arn:aws:iam::${local.account_id}:role/sfp-dev-*"]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ecs-tasks.amazonaws.com", "ec2.amazonaws.com", "vpc-flow-logs.amazonaws.com"]
    }
  }

  # The pipeline can never change its own badges or the Jenkins server's role
  statement {
    sid    = "DenyChangingPipelineIdentities"
    effect = "Deny"
    actions = [
      "iam:UpdateRole", "iam:UpdateAssumeRolePolicy", "iam:DeleteRole",
      "iam:PutRolePolicy", "iam:DeleteRolePolicy",
      "iam:AttachRolePolicy", "iam:DetachRolePolicy",
      "iam:TagRole", "iam:UntagRole",
    ]
    resources = local.protected_roles
  }
}

resource "aws_iam_role_policy" "deployer_iam" {
  name   = "scoped-iam-for-project-roles"
  role   = aws_iam_role.deployer.id
  policy = data.aws_iam_policy_document.deployer_iam.json
}

# ---------- Let the Jenkins server borrow exactly these two badges ----------
data "aws_iam_policy_document" "jenkins_assume" {
  statement {
    actions   = ["sts:AssumeRole"]
    resources = [aws_iam_role.ci_image_push.arn, aws_iam_role.deployer.arn]
  }
}

resource "aws_iam_role_policy" "jenkins_assume" {
  name   = "assume-ci-roles"
  role   = "sfp-dev-jenkins" # created by the main dev stack (jenkins.tf)
  policy = data.aws_iam_policy_document.jenkins_assume.json
}
