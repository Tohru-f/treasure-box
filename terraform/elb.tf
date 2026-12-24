# --------------------------
# target group
# --------------------------
resource "aws_lb_target_group" "tg_ft" {
  name        = "${local.name_prefix}-tg-ft"
  port        = 3000
  protocol    = "HTTP"
  target_type = "ip" # コンテナに個別に割り当てあられたPrivateIPアドレスをターゲットグループへ紐付けできる
  vpc_id      = aws_vpc.vpc.id
  tags = {
    Name = "${local.name_prefix}-tg-ft"
  }

  health_check {
    enabled             = true
    healthy_threshold   = 3 # healthyと判定するための規定回数
    interval            = 30
    path                = "/"            # ヘルスチェックのアドレス
    port                = "traffic-port" # ターゲットグループに設定したポート(3000)を流用
    protocol            = "HTTP"
    timeout             = 6
    unhealthy_threshold = 3 # unhealthyと判定するための規定回数
  }
}

resource "aws_lb_target_group" "tg_bk" {
  name        = "${local.name_prefix}-tg-bk"
  port        = 3000
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = aws_vpc.vpc.id
  tags = {
    Name = "${local.name_prefix}-tg-bk"
  }

  health_check {
    enabled             = true
    healthy_threshold   = 3 # healthyと判定するための規定回数
    interval            = 30
    path                = "/api/v1/health" # ヘルスチェックのアドレス
    port                = "traffic-port"   # ターゲットグループに設定したポート(3000)を流用
    protocol            = "HTTP"
    timeout             = 6
    unhealthy_threshold = 3 # unhealthyと判定するための規定回数
  }
}

# --------------------------
# ALB
# --------------------------
resource "aws_lb" "alb" {
  name               = "${local.name_prefix}-alb"
  internal           = false # 外部からのアクセスを受け付ける
  load_balancer_type = "application"
  security_groups = [
    aws_security_group.alb_sg.id
  ]
  subnets = [for s in aws_subnet.public : s.id]

  access_logs {
    bucket  = aws_s3_bucket.alb_access_log_bucket.id
    prefix  = "alb"
    enabled = true
  }
}

resource "aws_lb_listener" "alb_listener_http" {
  load_balancer_arn = aws_lb.alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"
    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

resource "aws_lb_listener" "alb_listener_https" {
  load_balancer_arn = aws_lb.alb.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06" # クライアントとTLS/SSL通信するためのセキュリティポリシー
  certificate_arn   = aws_acm_certificate.ssl_certificate.arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.tg_ft.arn
  }
}

# フロントエンドとバックエンドの振り分け用ルール
resource "aws_lb_listener_rule" "alb_listener_rule_for_backend" {
  listener_arn = aws_lb_listener.alb_listener_https.arn

  priority = 100

  condition {
    path_pattern {
      values = ["/api/*"]
    }
  }
  condition {
    host_header {
      values = ["${var.domain}"]
    }
  }

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.tg_bk.arn
  }
}