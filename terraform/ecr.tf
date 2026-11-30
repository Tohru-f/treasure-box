# --------------------------
# ECR for Frontend
# --------------------------
resource "aws_ecr_repository" "frontend_repository" {
  name = "${local.name_prefix}-frontend-repository"

  image_tag_mutability = "IMMUTABLE" # イメージの上書きを禁止

  tags = {
    Name = "${local.name_prefix}-frontend-repository"
  }
}

# --------------------------
# ECR for Backend
# --------------------------
resource "aws_ecr_repository" "backend_repository" {
  name                 = "${local.name_prefix}-backend-repository"
  image_tag_mutability = "IMMUTABLE"

  tags = {
    Name = "${local.name_prefix}-backend-repository"
  }
}