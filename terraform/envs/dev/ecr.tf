# =====================================================================
# Step 13: ECR: the warehouse for container images
# Jenkins will build the app image and push it here (Phase 4);
# Fargate will pull it from here through the private endpoints (Step 12).
# =====================================================================

resource "aws_ecr_repository" "app" {
  #checkov:skip=CKV_AWS_136:Lab uses AWS-managed encryption; customer-managed KMS keys (~$1/key/month) planned for prod
  name = "sfp-app"

  # IMMUTABLE: once a tag (e.g. a git commit SHA) is pushed, it can never be
  # overwritten. What was tested is exactly what gets deployed: no silent swaps.
  image_tag_mutability = "IMMUTABLE"

  # Scan every image for known vulnerabilities (CVEs) the moment it's pushed.
  # (Security Hub turned on Amazon Inspector, which can upgrade this to continuous "enhanced" scanning.)
  image_scanning_configuration {
    scan_on_push = true
  }

  # Images are encrypted at rest.
  encryption_configuration {
    encryption_type = "AES256"
  }

  # Lab convenience: lets `terraform destroy` delete the repo even if it still holds images.
  # In production you'd leave this false so images can't be wiped by accident.
  force_delete = true

  tags = { Name = "${local.name}-app" }
}

# ---------- Lifecycle policy: automatic housekeeping ----------
# Old images pile up, cost storage money and keep old vulnerabilities around.
resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Delete untagged images after 7 days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 7
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep only the 10 most recent images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 10
        }
        action = { type = "expire" }
      }
    ]
  })
}
