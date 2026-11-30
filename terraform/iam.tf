# --------------------------
# IAM Role and Policy for Task Execution Role
# --------------------------
# task execution role ECSがタスク(コンテナ)を起動する準備に必要なロール
resource "aws_iam_role" "ecs_task_execution" {
  name = "${local.name_prefix}-ecs-task-execution-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Sid    = ""
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution_policy" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy_attachment" "secrets_manager_readonly" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/AWSSecretsManagerClientReadOnlyAccess"
}

# --------------------------
# IAM Role and Policy for Task Role of Frontend
# --------------------------
resource "aws_iam_role" "ecs_task_role_for_frontend" {
  name = "${local.name_prefix}-ecs-task-role-for-frontend"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Sid    = ""
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      },
    ]
  })
}

# --------------------------
# IAM Role and Policy for Task Role of Backend
# --------------------------
resource "aws_iam_role" "ecs_task_role_for_backend" {
  name = "${local.name_prefix}-ecs_task_role_for_backend"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Sid    = ""
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      },
    ]
  })
}

resource "aws_iam_role_policy" "s3_access" {
  name = "${local.name_prefix}-s3-access"
  role = aws_iam_role.ecs_task_role_for_backend.name
  policy = jsonencode({
    Version : "2012-10-17"
    Statement : [
      {
        Effect : "Allow"
        Action : [
          "s3:GetObject",
          "s3:ListBucket",
          "s3:PutObject",
          "s3:DeleteObject"
        ],
        Resource : "*" # S3リソースを作ったら名前を指定する
      }
    ]
  })
}

# --------------------------
# IAM Policy Attach for Task Role of both frontend and backend
# --------------------------
locals {
  target_roles = [
    aws_iam_role.ecs_task_role_for_frontend.name,
    aws_iam_role.ecs_task_role_for_backend.name
  ]
}

resource "aws_iam_policy" "ssm_messages_policy" {
  name        = "${local.name_prefix}-ssm-messages-policy"
  description = "shared policy for frontend and backend of task role"
  policy = jsonencode({
    Version : "2012-10-17"
    Statement : [
      {
        Effect : "Allow"
        Action : [
          "ssmmessages:CreateControlChannel",
          "ssmmessages:CreateDataChannel",
          "ssmmessages:OpenControlChannel",
          "ssmmessages:OpenDataChannel"
        ],
        Resource : "*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "shared_policy_attach_for_ssm_messages" {
  for_each   = toset(local.target_roles)
  role       = each.value
  policy_arn = aws_iam_policy.ssm_messages_policy.arn
}