# --------------------------
# Route53
# --------------------------
# アプリのドメインを設定。既にAWSで登録していドメインを使用
resource "aws_route53_zone" "route53_zone" { # ホストゾーンの作成
  name          = var.domain
  force_destroy = false # レコードがある場合、削除エラーを出す

  tags = {
    Name = "${local.name_prefix}-route53-zone"
  }
}

# Aレコードの生成
resource "aws_route53_record" "route53_record" {
  zone_id = aws_route53_zone.route53_zone.id
  name    = var.domain # このドメイン名にアクセスすると名前解決でALBからアプリ(IPアドレス)へ転送
  type    = "A"
  alias {
    name                   = aws_lb.alb.dns_name
    zone_id                = aws_lb.alb.zone_id
    evaluate_target_health = true # ALB側のヘルスチェックを監視
  }
}

# NSレコードはホストゾーン作成時に自動生成されるため、別途作成は不要