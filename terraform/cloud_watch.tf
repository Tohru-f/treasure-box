# --------------------------
# Cloud Watch
# --------------------------
resource "aws_kms_key" "cloudwatch_log_kms_key" {
  description = "kms key for application's cloudwatch"
  # キー削除をリクエストした後に完全削除までの猶予期間
  deletion_window_in_days = 10
  # 年1回実施のキーのローテーションを有効設定
  enable_key_rotation = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        "Sid" : "EnableIAMUserPermissions",
        "Effect" : "Allow",
        "Principal" : {
          "AWS" : "arn:aws:iam::${data.aws_caller_identity.self.account_id}:root"
        },
        "Action" : "kms:*",
        "Resource" : "*" # 当該KMSキー自身を指す
      },
      {
        "Effect" : "Allow",
        "Principal" : {
          "Service" : "logs.${var.region}.amazonaws.com"
        },
        "Action" : [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey",
          "kms:DescribeKey"
        ],
        "Resource" : "*", # 当該KMSキー自身を指す
        # "Condition" : {   # どのCloudWatch Logs グループからのリクエストならこのキーを使わせるか
        #   "ArnLike" : {
        #     "kms:EncryptionContext:aws:logs:arn" : [
        #       "arn:aws:logs:${var.region}:${data.aws_caller_identity.self.account_id}:log-group:/ecs/frontend:*",
        #       "arn:aws:logs:${var.region}:${data.aws_caller_identity.self.account_id}:log-group:/ecs/backend:*"
        #     ]
        #   }
        # }
      }
    ]
  })
}

resource "aws_kms_alias" "cloudwatch_log_kms_key_alias" {
  name          = "alias/${local.name_prefix}-cloudwatch-logs"
  target_key_id = aws_kms_key.cloudwatch_log_kms_key.key_id
}

resource "aws_cloudwatch_log_group" "ecs_for_frontend" {
  name              = "/ecs/frontend"
  retention_in_days = 30
  kms_key_id        = aws_kms_key.cloudwatch_log_kms_key.arn
}

resource "aws_cloudwatch_log_group" "ecs_for_backend" {
  name              = "/ecs/backend"
  retention_in_days = 30
  kms_key_id        = aws_kms_key.cloudwatch_log_kms_key.arn
}

# 登録したメールアドレスへの通知設定
resource "aws_sns_topic" "send_email_topic" {
  name = "${local.name_prefix}-send-email-topic"
}

resource "aws_sns_topic_subscription" "send_email_subscription" {
  topic_arn = aws_sns_topic.send_email_topic.arn
  protocol  = "email"
  endpoint  = var.email_address
}

output "sns_topic_arn" {
  value = aws_sns_topic.send_email_topic.arn
}

# フロントエンド
resource "aws_cloudwatch_log_metric_filter" "frontend_error_count" {
  name           = "${local.name_prefix}-frontend-error-count"
  pattern        = "\"Error:\"" # 複数入れたい場合は?A ?BでOR条件、A BでAND条件 :を含むとエスケープが必要
  log_group_name = aws_cloudwatch_log_group.ecs_for_frontend.name

  metric_transformation {
    name          = "FrontendErrorCount"
    namespace     = "treasure-box/ecs"
    value         = "1"
    default_value = "0" # エラーが無い期間でも0のデータポイントが記録され、グラフや欠損判定に役立つ
  }
}

resource "aws_cloudwatch_metric_alarm" "frontend_error" {
  alarm_name          = "${local.name_prefix}-frontend-error"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = aws_cloudwatch_log_metric_filter.frontend_error_count.metric_transformation[0].name
  namespace           = aws_cloudwatch_log_metric_filter.frontend_error_count.metric_transformation[0].namespace
  period              = 300
  statistic           = "Sum"
  threshold           = 5
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.send_email_topic.arn]
}

# バックエンド
resource "aws_cloudwatch_log_metric_filter" "backend_error_count" {
  name           = "${local.name_prefix}-backend-error-count"
  pattern        = "ERROR"
  log_group_name = aws_cloudwatch_log_group.ecs_for_backend.name

  metric_transformation {
    name          = "BackendErrorCount"
    namespace     = "treasure-box/ecs"
    value         = "1"
    default_value = "0" # エラーが無い期間でも0のデータポイントが記録され、グラフや欠損判定に役立つ
  }
}

resource "aws_cloudwatch_metric_alarm" "backend_error" {
  alarm_name          = "${local.name_prefix}-backend-error"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = aws_cloudwatch_log_metric_filter.backend_error_count.metric_transformation[0].name
  namespace           = aws_cloudwatch_log_metric_filter.backend_error_count.metric_transformation[0].namespace
  period              = 300
  statistic           = "Sum"
  threshold           = 5
  treat_missing_data  = "notBreaching" #エラーログが出ない時にデータ欠損が起きても誤ってアラームをならさないように
  alarm_actions       = [aws_sns_topic.send_email_topic.arn]
}

locals {
  ecs_services = {
    frontend = {
      cpu_alarm_name       = "${local.name_prefix}-frontend-ecs-cpu"
      memory_alarm_name    = "${local.name_prefix}-frontend-ecs-memory"
      unhealthy_alarm_name = "${local.name_prefix}-frontend-alb-unhealthy"
      service_name         = aws_ecs_service.frontend.name
      target_group         = aws_lb_target_group.tg_ft
    }
    backend = {
      cpu_alarm_name       = "${local.name_prefix}-backend-ecs-cpu"
      memory_alarm_name    = "${local.name_prefix}-backend-ecs-memory"
      unhealthy_alarm_name = "${local.name_prefix}-backend-alb-unhealthy"
      service_name         = aws_ecs_service.backend.name
      target_group         = aws_lb_target_group.tg_bk
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "ecs_cpu" {
  for_each = local.ecs_services

  alarm_name          = each.value.cpu_alarm_name
  namespace           = "AWS/ECS"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 3
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    ClusterName = aws_ecs_cluster.ecs_cluster.name
    ServiceName = each.value.service_name
  }

  alarm_actions = [aws_sns_topic.send_email_topic.arn]
  ok_actions    = [aws_sns_topic.send_email_topic.arn]
}

resource "aws_cloudwatch_metric_alarm" "ecs_memory" {
  for_each = local.ecs_services

  alarm_name          = each.value.memory_alarm_name
  namespace           = "AWS/ECS"
  metric_name         = "MemoryUtilization"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 3
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    ClusterName = aws_ecs_cluster.ecs_cluster.name
    ServiceName = each.value.service_name
  }

  alarm_actions = [aws_sns_topic.send_email_topic.arn]
  ok_actions    = [aws_sns_topic.send_email_topic.arn]
}

# RDS
resource "aws_cloudwatch_metric_alarm" "rds_cpu" {
  alarm_name          = "${local.name_prefix}-rds-cpu"
  namespace           = "AWS/RDS"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 3
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.postgresql.identifier
  }

  alarm_actions = [aws_sns_topic.send_email_topic.arn]
  ok_actions    = [aws_sns_topic.send_email_topic.arn]
}

resource "aws_cloudwatch_metric_alarm" "rds_free_storage" {
  alarm_name          = "${local.name_prefix}-rds-free-storage"
  namespace           = "AWS/RDS"
  metric_name         = "FreeStorageSpace"
  statistic           = "Minimum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 5 * 1024 * 1024 * 1024 # 5GB
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.postgresql.identifier
  }

  alarm_actions = [aws_sns_topic.send_email_topic.arn]
  ok_actions    = [aws_sns_topic.send_email_topic.arn]
}

resource "aws_cloudwatch_metric_alarm" "rds_freeable_memory" {
  alarm_name          = "${local.name_prefix}-rds-freeable-memory"
  namespace           = "AWS/RDS"
  metric_name         = "FreeableMemory"
  statistic           = "Minimum"
  period              = 300
  evaluation_periods  = 3
  threshold           = 256 * 1024 * 1024 # 256MB
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.postgresql.identifier
  }

  alarm_actions = [aws_sns_topic.send_email_topic.arn]
  ok_actions    = [aws_sns_topic.send_email_topic.arn]
}

# ALB
resource "aws_cloudwatch_metric_alarm" "alb_target_5xx" {
  alarm_name          = "${local.name_prefix}-alb-target-5xx"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HTTPCode_Target_5XX_Count"
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 5
  datapoints_to_alarm = 3 # 5分中3分間条件を超えると通知し、一時的な増加で通知がしないように設定
  threshold           = 10
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.alb.arn_suffix
  }

  alarm_actions = [aws_sns_topic.send_email_topic.arn]
  ok_actions    = [aws_sns_topic.send_email_topic.arn]
}

resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  alarm_name          = "${local.name_prefix}-alb-5xx"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HTTPCode_ELB_5XX_Count"
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 5
  datapoints_to_alarm = 3
  threshold           = 10
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.alb.arn_suffix
  }

  alarm_actions = [aws_sns_topic.send_email_topic.arn]
  ok_actions    = [aws_sns_topic.send_email_topic.arn]
}

resource "aws_cloudwatch_metric_alarm" "alb_unhealthy" {
  for_each = local.ecs_services

  alarm_name          = each.value.unhealthy_alarm_name
  namespace           = "AWS/ApplicationELB"
  metric_name         = "UnHealthyHostCount"
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.alb.arn_suffix
    TargetGroup  = each.value.target_group.arn_suffix
  }

  alarm_actions = [aws_sns_topic.send_email_topic.arn]
  ok_actions    = [aws_sns_topic.send_email_topic.arn]
}

resource "aws_cloudwatch_metric_alarm" "alb_response_time" {
  alarm_name          = "${local.name_prefix}-alb-response-time"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "TargetResponseTime"
  extended_statistic  = "p90"
  period              = 60
  evaluation_periods  = 5
  datapoints_to_alarm = 3
  threshold           = 2
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.alb.arn_suffix
  }

  alarm_actions = [aws_sns_topic.send_email_topic.arn]
  ok_actions    = [aws_sns_topic.send_email_topic.arn]
}