# --------------------------
# S3 bucket for app
# --------------------------
resource "aws_s3_bucket" "app_bucket" {
  bucket = "${local.name_prefix}-app-bucket"
}

resource "aws_s3_bucket_public_access_block" "app_bucket" {
  bucket                  = aws_s3_bucket.app_bucket.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
  depends_on = [
    aws_s3_bucket.app_bucket
  ]
}

# バケット所有者がバケット内の全オブジェクトに対して所有権を持つ
resource "aws_s3_bucket_ownership_controls" "app_ownership_control" {
  bucket = aws_s3_bucket.app_bucket.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# 過去のバージョンを残して、データの保護や変更履歴管理
resource "aws_s3_bucket_versioning" "app_bucket" {
  bucket = aws_s3_bucket.app_bucket.id
  versioning_configuration {
    status = "Enabled"
  }
}

# 古いバージョンのデータの保存期間
resource "aws_s3_bucket_lifecycle_configuration" "app_bucket" {
  depends_on = [aws_s3_bucket_versioning.app_bucket]

  bucket = aws_s3_bucket.app_bucket.id

  rule {
    id = "config"

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    status = "Enabled"
  }
}

resource "aws_kms_key" "s3_for_app_bucket" {
  description             = "S3 bucket encryption key for ${local.name_prefix}-app-bucket"
  deletion_window_in_days = 10
  enable_key_rotation     = true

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
        "Sid" : "Allow S3 via Service for app role"
        "Effect" : "Allow",
        "Principal" : {
          "AWS" : "${aws_iam_role.ecs_task_role_for_backend.arn}"
        },
        "Action" : [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey",
          "kms:DescribeKey"
        ],
        "Resource" : "*", # 当該KMSキー自身を指す
        "Condition" : {   # S3経由の操作に絞る
          "StringEquals" : {
            "kms:ViaService" : [
              "s3.${var.region}.amazonaws.com"
            ]
          }
        }
      }
    ]
  })
}

resource "aws_kms_alias" "s3" {
  name          = "alias/${local.name_prefix}-s3-app-bucket-key"
  target_key_id = aws_kms_key.s3_for_app_bucket.key_id
}

resource "aws_s3_bucket_server_side_encryption_configuration" "app_bucket" {
  bucket = aws_s3_bucket.app_bucket.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.s3_for_app_bucket.arn
    }
    bucket_key_enabled = true
  }
}

# --------------------------
# S3 bucket for alb access log
# --------------------------
resource "aws_s3_bucket" "alb_access_log_bucket" {
  bucket = "${local.name_prefix}-alb-access-log-bucket"
}

resource "aws_s3_bucket_public_access_block" "access_log_bucket" {
  bucket                  = aws_s3_bucket.alb_access_log_bucket.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
  depends_on = [
    aws_s3_bucket.alb_access_log_bucket
  ]
}

# バケット所有者がバケット内の全オブジェクトに対して所有権を持つ
resource "aws_s3_bucket_ownership_controls" "access_log_ownership_control" {
  bucket = aws_s3_bucket.alb_access_log_bucket.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

data "aws_iam_policy_document" "iam_policy_for_access_log" {
  # サービス主体を指定することで、ELBのログ配信サービスにだけ権限を絞り込める
  statement {
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["logdelivery.elasticloadbalancing.amazonaws.com"]
    }
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.alb_access_log_bucket.arn}/alb/AWSLogs/${var.allowed_account_id}/*"]
  }
}

resource "aws_s3_bucket_policy" "access_log_bucket" {
  bucket = aws_s3_bucket.alb_access_log_bucket.id
  policy = data.aws_iam_policy_document.iam_policy_for_access_log.json
}

# 静的ファイルバケットと違い、アクセスログは無期限で保管するべきではないので削除期限を設ける
resource "aws_s3_bucket_lifecycle_configuration" "access_log_lifecycle" {
  bucket = aws_s3_bucket.alb_access_log_bucket.id

  rule {
    id     = "transition and delete rule for access log"
    status = "Enabled"

    transition {
      days          = 180
      storage_class = "STANDARD_IA"
    }

    expiration {
      days = 365
    }
  }
}

# SSE-S3による暗号化はデフォルトだが、明示的に記述することで設定内容を確認できる
resource "aws_s3_bucket_server_side_encryption_configuration" "alb_access_log_bucket" {
  bucket = aws_s3_bucket.alb_access_log_bucket.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}