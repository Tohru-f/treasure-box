# --------------------------
# SES
# --------------------------
# SESドメインIDの作成
# resource "aws_ses_domain_identity" "ses_domain" {
#   domain = var.domain
# }

# DKIM設定　メール送信時に迷惑メール判定を回避しやすくなる
# resource "aws_ses_domain_dkim" "ses_dkim" {
#   domain = aws_ses_domain_identity.ses_domain.domain
# }


# resource "aws_route53_record" "ses_dkim" {
#   count = 3
#   zone_id = aws_route53_zone.route53_zone.zone_id
#   name = "${element(aws_ses_domain_dkim.ses-dkim.dkim_tokens, count.index)}._domainkey.${var.domain}"
#   type = "CNAME"
#   ttl = "600"
#   records = [""]
# }

# メール配信機能実装時に改めて作る