# --------------------------
# RDS subnet group
# --------------------------
resource "aws_db_subnet_group" "rds_subnet_group" {
  name       = "${local.name_prefix}-rds-subnet-group"
  subnet_ids = [for s in aws_subnet.private_for_db : s.id]

  tags = {
    Name = "${local.name_prefix}-rds-subnet-group"
  }
}

# --------------------------
# RDS parameter group
# --------------------------
resource "aws_db_parameter_group" "db_parameter_group" {
  name        = "${local.name_prefix}-db-parameter-group"
  family      = "postgres18"
  description = "Custom parameter group"

  # 1秒以上のクエリをログ出力
  parameter {
    name  = "log_min_duration_statement"
    value = "1000"
  }

  # 接続ログを残す
  parameter {
    name  = "log_connections"
    value = "receipt,authentication,authorization"
  }

  # 切断ログを残す
  parameter {
    name  = "log_disconnections"
    value = "1"
  }

  # チェックポイントの頻度を把握
  parameter {
    name         = "log_checkpoints"
    value        = "1"
    apply_method = "pending-reboot" # デフォルトのimmediate選択不可
  }

  # 以下は本番用
  # 監査ログ: pgaudit拡張をプリロードする(static。再起動が必要)
  # parameter {
  #   name         = "shared_preload_libraries"
  #   value        = "pgaudit"
  #   apply_method = "pending-reboot"
  # }

  # 監査対象: DDL(スキーマ変更)とWRITE(更新系)を記録する
  # parameter {
  #   name  = "pgaudit.log"
  #   value = "ddl,write"
  # }
}

# --------------------------
# RDS instance
# --------------------------

resource "aws_db_instance" "postgresql" {
  engine         = "postgres"
  engine_version = "18.7"

  identifier = "${local.name_prefix}-db"

  username = "postgres"

  # password = random_password.db_password.result
  manage_master_user_password = true

  # パスワードローテーションの設定を加える

  instance_class = "db.t3.micro"

  allocated_storage     = 20
  max_allocated_storage = 50
  storage_type          = "gp3"
  storage_encrypted     = true

  multi_az               = false
  availability_zone      = "${var.region}a" #学習目的のため シングルAZを採用
  db_subnet_group_name   = aws_db_subnet_group.rds_subnet_group.name
  vpc_security_group_ids = [aws_security_group.db_sg.id]
  publicly_accessible    = false
  port                   = 5432

  db_name              = "treasure_box_rds"
  parameter_group_name = aws_db_parameter_group.db_parameter_group.name

  backup_window              = "17:00-18:00"
  backup_retention_period    = 7
  maintenance_window         = "Sun:19:00-Sun:20:00"
  auto_minor_version_upgrade = false

  deletion_protection = true
  skip_final_snapshot = false

  apply_immediately = false

  tags = {
    Name = "${local.name_prefix}-db"
  }
}

output "aws_rds_db_password_arn" {
  value = aws_db_instance.postgresql.master_user_secret[0].secret_arn
}