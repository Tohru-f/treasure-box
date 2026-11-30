# S3
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.vpc.id
  vpc_endpoint_type = "Gateway"
  service_name      = "com.amazonaws.ap-northeast-1.s3"
  tags = {
    Name = "${local.name_prefix}-s3"
  }
}

resource "aws_vpc_endpoint_route_table_association" "s3" {
  vpc_endpoint_id = aws_vpc_endpoint.s3.id
  for_each        = aws_route_table.private_route_table_for_app
  route_table_id  = each.value.id
  depends_on      = [aws_vpc_endpoint.s3]
}