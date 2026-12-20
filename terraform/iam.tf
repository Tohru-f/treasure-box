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

# resource "aws_iam_role_policy_attachment" "ecs_task_execution_policy" {
#   role       = aws_iam_role.ecs_task_execution.name
#   policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
# }

resource "aws_iam_policy" "ecs_task_execution_custom" {
  name = "${local.name_prefix}-ecs-task-execution-custom"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "EcrAuthToken"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid    = "EcrPullImage"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage"
        ]
        Resource = [
          aws_ecr_repository.frontend_repository.arn,
          aws_ecr_repository.backend_repository.arn,
        ]
      },
      {
        Sid    = "CloudWatchLogsWrite"
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = [
          "${aws_cloudwatch_log_group.ecs_for_frontend.arn}:*",
          "${aws_cloudwatch_log_group.ecs_for_backend.arn}:*"
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution_custom" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = aws_iam_policy.ecs_task_execution_custom.arn
}

data "aws_kms_alias" "ssm" {
  name = "alias/aws/ssm"
}

resource "aws_iam_policy" "get_parameter_store" {
  name = "${local.name_prefix}-get-parameter-store"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ssm:GetParameters"
        ]
        Resource = "${data.aws_ssm_parameter.secret_key_base.arn}"
      },
      {
        Effect = "Allow"
        Action = [
          "kms:Decrypt"
        ]
        Resource = "${data.aws_kms_alias.ssm.target_key_arn}"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "get_parameter_store" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = aws_iam_policy.get_parameter_store.arn
}

data "aws_kms_alias" "sm" {
  name = "alias/aws/secretsmanager"
}

resource "aws_iam_policy" "secrets_manager_rds_password" {
  name = "${local.name_prefix}-secrets-manager-rds-password"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue"
        ]
        Resource = "${aws_db_instance.postgresql.master_user_secret[0].secret_arn}"
      },
      {
        Effect = "Allow"
        Action = [
          "kms:Decrypt"
        ]
        Resource = "${data.aws_kms_alias.sm.target_key_arn}"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "secrets_manager_rds_password" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = aws_iam_policy.secrets_manager_rds_password.arn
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
        Resource : [aws_s3_bucket.app_bucket.arn, "${aws_s3_bucket.app_bucket.arn}/*"]
      }
    ]
  })
}

resource "aws_iam_role_policy" "ecs_backend_s3_kms" {
  name = "${local.name_prefix}-ecs-backend-s3-kms"
  role = aws_iam_role.ecs_task_role_for_backend.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowAppBucketKms"
        Effect = "Allow"
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey",
          "kms:DescribeKey"
        ]
        Resource = aws_kms_key.s3_for_app_bucket.arn
        Condition = {
          StringEquals = {
            "kms:ViaService" = "s3.${var.region}.amazonaws.com"
          }
        }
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