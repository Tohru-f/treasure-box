# -------------------------------
# VPC
# -------------------------------
resource "aws_vpc" "vpc" {
  cidr_block                       = "10.0.0.0/16"
  instance_tenancy                 = "default"
  enable_dns_support               = true
  enable_dns_hostnames             = true
  assign_generated_ipv6_cidr_block = false

  tags = {
    Name = "${local.name_prefix}-vpc"
  }
}

# -------------------------------
# Subnet
# -------------------------------
resource "aws_subnet" "public" {
  for_each = {
    "1a" = { az = "ap-northeast-1a", cidr = "10.0.1.0/24" }
    "1d" = { az = "ap-northeast-1d", cidr = "10.0.2.0/24" }
  }
  vpc_id                  = aws_vpc.vpc.id
  availability_zone       = each.value.az
  cidr_block              = each.value.cidr
  map_public_ip_on_launch = true

  tags = {
    Name = "${local.name_prefix}-public-subnet-${each.key}"
  }
}

# ECS側のサブネットはECRなどのサービスにPrivate Linkを使ってアクセスする必要があるため、DBのサブネットと分ける
resource "aws_subnet" "private_for_app" {
  for_each = {
    "1a" = { az = "ap-northeast-1a", cidr = "10.0.11.0/24" }
    "1d" = { az = "ap-northeast-1d", cidr = "10.0.12.0/24" }
  }

  vpc_id                  = aws_vpc.vpc.id
  availability_zone       = each.value.az
  cidr_block              = each.value.cidr
  map_public_ip_on_launch = false

  tags = {
    Name = "${local.name_prefix}-private-subnet-for-app-${each.key}"
  }
}

# DB用はECS用と分けることでセキュリティ強化
resource "aws_subnet" "private_for_db" {
  for_each = {
    "1a" = { az = "ap-northeast-1a", cidr = "10.0.21.0/24" }
    "1d" = { az = "ap-northeast-1d", cidr = "10.0.22.0/24" }
  }

  vpc_id                  = aws_vpc.vpc.id
  availability_zone       = each.value.az
  cidr_block              = each.value.cidr
  map_public_ip_on_launch = false

  tags = {
    Name = "${local.name_prefix}-private-subnet-for-db-${each.key}"
  }
}

# -------------------------------
# Route table
# -------------------------------
# アタッチするIGWはひとつだけなので、ルートテーブルを１つに集約する
resource "aws_route_table" "public_route_table" {
  vpc_id = aws_vpc.vpc.id
  tags = {
    Name = "${local.name_prefix}-public-route-table"
  }
}

resource "aws_route_table_association" "public" {
  for_each       = aws_subnet.public
  subnet_id      = each.value.id
  route_table_id = aws_route_table.public_route_table.id
}

resource "aws_route_table" "private_route_table_for_app" {
  for_each = aws_subnet.private_for_app
  vpc_id   = aws_vpc.vpc.id
  tags = {
    Name = "${local.name_prefix}-private-route-table-for-app-${each.key}"
  }
}

resource "aws_route_table_association" "private_for_app" {
  for_each       = aws_subnet.private_for_app
  subnet_id      = each.value.id
  route_table_id = aws_route_table.private_route_table_for_app[each.key].id
}

resource "aws_route_table" "private_route_table_for_db" {
  for_each = aws_subnet.private_for_db
  vpc_id   = aws_vpc.vpc.id
  tags = {
    Name = "${local.name_prefix}-private-route-table-for-db-${each.key}"
  }
}

resource "aws_route_table_association" "private_for_db" {
  for_each       = aws_subnet.private_for_db
  subnet_id      = each.value.id
  route_table_id = aws_route_table.private_route_table_for_db[each.key].id
}

# -------------------------------
# Internet Gateway
# -------------------------------
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.vpc.id

  tags = {
    Name = "${local.name_prefix}-igw"
  }
}

resource "aws_route" "public_route_table_igw" {
  route_table_id         = aws_route_table.public_route_table.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.igw.id
}

# -------------------------------
# Elastic IP
# -------------------------------
resource "aws_eip" "nat_eip" {
  for_each = aws_subnet.public

  domain = "vpc"
  tags = {
    Name = "${local.name_prefix}-nat-eip-${each.key}"
  }
}

# -------------------------------
# Nat Gateway
# -------------------------------
resource "aws_nat_gateway" "nat_gateway" {
  for_each      = aws_subnet.public
  allocation_id = aws_eip.nat_eip[each.key].id
  subnet_id     = each.value.id
  tags = {
    Name = "${local.name_prefix}-nat-gateway-${each.key}"
  }
  depends_on = [aws_eip.nat_eip, aws_internet_gateway.igw]
}

resource "aws_route" "private_route_table_nat_gateway" {
  for_each               = aws_route_table.private_route_table_for_app
  route_table_id         = each.value.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.nat_gateway[each.key].id
}

resource "aws_route_table_association" "private_for_app_nat_gateway" {
  for_each       = aws_subnet.private_for_app
  subnet_id      = each.value.id
  route_table_id = aws_route_table.private_route_table_for_app[each.key].id
}

# NatGatewayは必ずパブリックサブネットに付与する必要がある
# aws_routeを作って、プライベートのルートテーブルとnat_gatewayを関連づける