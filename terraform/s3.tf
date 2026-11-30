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
    resources = ["${aws_s3_bucket.alb_access_log_bucket.arn}/AWSLogs/*"]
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