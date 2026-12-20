# --------------------------
# ECS Cluster
# --------------------------
resource "aws_ecs_cluster" "ecs_cluster" {
  name = "${local.name_prefix}-cluster"

  setting {
    name  = "containerInsights"
    value = "enabled"
  }

  tags = {
    Name = "${local.name_prefix}-cluster"
  }
}

# --------------------------
# ECS task definition for Frontend
# --------------------------
data "aws_caller_identity" "self" {} # アカウントIDを動的に取得する

resource "aws_ecs_task_definition" "frontend_task_definition" {
  family                   = "treasure-box-frontend-task-definition"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = 512
  memory                   = 1024
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn
  task_role_arn            = aws_iam_role.ecs_task_role_for_frontend.arn
  skip_destroy             = true # 障害発生・代わりのリソースが必要になった時に古い定義を保持するかどうか
  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  # イメージタグは後で書き換える。latestではなく、commit-id推奨
  container_definitions = jsonencode([
    {
      name      = "${local.name_prefix}-frontend-app"
      image     = "${data.aws_caller_identity.self.account_id}.dkr.ecr.${var.region}.amazonaws.com/${local.name_prefix}-frontend-repository:${var.frontend_image_tag}"
      cpu       = 256
      memory    = 512
      essential = true # このコンテナが失敗または正常終了すると他の全てのコンテナも強制停止してタスクを終了させる
      portMappings = [
        {
          containerPort = 3000
          hostPort      = 3000
        }
      ]
      environment = [
        {
          name  = "API_BASE_URL",
          value = "https://${var.domain}/api/v1"
        },
        {
          name  = "HOSTNAME",
          value = "0.0.0.0"
        }
      ]
      healthCheck = {
        command     = ["CMD-SHELL", "curl -f http://localhost:3000/ || exit 1"]
        interval    = 30
        timeout     = 5
        retries     = 3
        startPeriod = 240
      }
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.ecs_for_frontend.name
          awslogs-region        = "${var.region}"
          awslogs-stream-prefix = "ecs"
        }
      }
    }
  ])
}

# --------------------------
# ECS Service for Frontend
# --------------------------
resource "aws_ecs_service" "frontend" {
  name                               = "${local.name_prefix}-frontend"
  cluster                            = aws_ecs_cluster.ecs_cluster.id
  task_definition                    = aws_ecs_task_definition.frontend_task_definition.arn
  desired_count                      = 1
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }
  launch_type            = "FARGATE"
  enable_execute_command = true

  network_configuration {
    assign_public_ip = false
    security_groups  = ["${aws_security_group.app_sg.id}"]
    subnets          = [for s in aws_subnet.private_for_app : s.id]
  }

  load_balancer {
    container_name   = "${local.name_prefix}-frontend-app"
    container_port   = 3000
    target_group_arn = aws_lb_target_group.tg_ft.arn
  }
}

# --------------------------
# ECS task definition for Backend
# --------------------------
resource "aws_ecs_task_definition" "backend_task_definition" {
  family                   = "treasure-box-backend-task-definition"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = 512
  memory                   = 1024
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn
  task_role_arn            = aws_iam_role.ecs_task_role_for_backend.arn
  skip_destroy             = true
  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  # イメージタグは後で書き換える。latestではなく、commit-id推奨
  container_definitions = jsonencode([
    {
      name      = "${local.name_prefix}-backend-app"
      image     = "${data.aws_caller_identity.self.account_id}.dkr.ecr.${var.region}.amazonaws.com/${local.name_prefix}-backend-repository:${var.backend_image_tag}"
      cpu       = 256
      memory    = 512
      essential = true # このコンテナが失敗または正常終了すると他の全てのコンテナも強制停止してタスクを終了させる
      portMappings = [
        {
          containerPort = 3000
          hostPort      = 3000
        }
      ]
      secrets = [
        {
          name      = "DATABASE_PASSWORD"
          valueFrom = "${aws_db_instance.postgresql.master_user_secret[0].secret_arn}:password::"
        },
        {
          name      = "SECRET_KEY_BASE"
          valueFrom = "${data.aws_ssm_parameter.secret_key_base.arn}"
        }
      ]
      environment = [
        {
          name  = "RAILS_ENV"
          value = "production"
        },
        {
          name  = "ENDPOINT"
          value = aws_db_instance.postgresql.endpoint
        },
        {
          name  = "DATABASE_NAME"
          value = aws_db_instance.postgresql.db_name
        },
        {
          name  = "USERNAME"
          value = aws_db_instance.postgresql.username
        }
      ]
      healthCheck = {
        command     = ["CMD-SHELL", "curl -f http://localhost:3000/api/v1/health || exit 1"]
        interval    = 30
        timeout     = 5
        retries     = 3
        startPeriod = 300
      }
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.ecs_for_backend.name
          awslogs-region        = "${var.region}"
          awslogs-stream-prefix = "ecs"
        }
      }
    }
  ])
}

# --------------------------
# ECS Task_definition for migration
# --------------------------
resource "aws_ecs_task_definition" "backend_task_definition_for_migration" {
  family                   = "treasure-box-backend-task-definition_for_migration"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = 512
  memory                   = 1024
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn
  task_role_arn            = aws_iam_role.ecs_task_role_for_backend.arn
  skip_destroy             = true
  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  # イメージタグは後で書き換える。latestではなく、commit-id推奨
  container_definitions = jsonencode([
    {
      name      = "${local.name_prefix}-backend-app"
      image     = "${data.aws_caller_identity.self.account_id}.dkr.ecr.${var.region}.amazonaws.com/${local.name_prefix}-backend-repository:${var.backend_image_tag}"
      cpu       = 256
      memory    = 512
      essential = true # このコンテナが失敗または正常終了すると他の全てのコンテナも強制停止してタスクを終了させる
      command   = ["/bin/sh", "-c", "bundle exec rails db:prepare RAILS_ENV=production && echo 'Migration  complete'"]
      portMappings = [
        {
          containerPort = 3000
          hostPort      = 3000
        }
      ]
      secrets = [
        {
          name      = "DATABASE_PASSWORD"
          valueFrom = "${aws_db_instance.postgresql.master_user_secret[0].secret_arn}:password::"
        },
        {
          name      = "SECRET_KEY_BASE"
          valueFrom = "${data.aws_ssm_parameter.secret_key_base.arn}"
        }
      ]
      environment = [
        {
          name  = "RAILS_ENV"
          value = "production"
        },
        {
          name  = "ENDPOINT"
          value = aws_db_instance.postgresql.endpoint
        },
        {
          name  = "DATABASE_NAME"
          value = aws_db_instance.postgresql.db_name
        },
        {
          name  = "USERNAME"
          value = aws_db_instance.postgresql.username
        }
      ]
      healthCheck = {
        command     = ["CMD-SHELL", "curl -f http://localhost:3000/api/v1/health || exit 1"]
        interval    = 30
        timeout     = 5
        retries     = 3
        startPeriod = 300
      }
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.ecs_for_backend.name
          awslogs-region        = "${var.region}"
          awslogs-stream-prefix = "ecs"
        }
      }
    }
  ])
}

# --------------------------
# ECS Service for Backend
# --------------------------
resource "aws_ecs_service" "backend" {
  name                               = "${local.name_prefix}-backend"
  cluster                            = aws_ecs_cluster.ecs_cluster.id
  task_definition                    = aws_ecs_task_definition.backend_task_definition.arn
  desired_count                      = 1
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }
  launch_type            = "FARGATE"
  enable_execute_command = true

  network_configuration {
    assign_public_ip = false
    security_groups  = ["${aws_security_group.app_sg.id}"]
    subnets          = [for s in aws_subnet.private_for_app : s.id]
  }

  load_balancer {
    container_name   = "${local.name_prefix}-backend-app"
    container_port   = 3000
    target_group_arn = aws_lb_target_group.tg_bk.arn
  }
}