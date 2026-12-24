# --------------------------
# Certificate
# --------------------------
resource "aws_acm_certificate" "ssl_certificate" {
  domain_name               = var.domain
  subject_alternative_names = ["*.${var.domain}"]
  validation_method         = "DNS" # CNAMEレコードをDNSに追加して所有権証明

  tags = {
    Name = "${local.name_prefix}-ssl-certificate"
  }

  lifecycle {
    create_before_destroy = true # 更新時に先に新しい証明書を作ってから古い証明書を削除
  }

  depends_on = [
    aws_route53_zone.route53_zone
  ]
}

# ACM証明書のDNS検証に必要なCNAMEレコードを生成する
resource "aws_route53_record" "route53_acm_dns_resolve" {
  for_each = {
    for dvo in aws_acm_certificate.ssl_certificate.domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      type   = dvo.resource_record_type
      record = dvo.resource_record_value
    }
  }

  allow_overwrite = true # 同名のレコードが存在しても上書きする
  zone_id         = aws_route53_zone.route53_zone.id
  # Route53のレコードリソースの値としてセットする
  name    = each.value.name
  type    = each.value.type
  ttl     = 600 # DNSレコードのキャッシュ保持許容時間
  records = [each.value.record]
}

# ドメインが使用可能と判定されるまでterraformの処理を待機させる設定
resource "aws_acm_certificate_validation" "certificate_validation" {
  certificate_arn         = aws_acm_certificate.ssl_certificate.arn
  validation_record_fqdns = [for record in aws_route53_record.route53_acm_dns_resolve : record.fqdn]
}