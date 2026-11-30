# --------------------------
# Terraform configuration
# --------------------------
terraform {
  required_version = "~> 1.16.0" // バッチバージョンのみ自動追従
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.68.0" // バッチバージョンのみ自動追従
    }
  }
  backend "s3" {
    bucket = "treasure-box-production-tfstate-bucket"
    key    = "prod/terraform.tfstate" # バケット内のパス
    # kms_key_idはbackend.hclから値を取得する。backend.hclは.gitignoreの対象に設定。backendではtfvarsから値を取得できたいため
    region       = "ap-northeast-1"
    encrypt      = true
    profile      = "terraform"
    use_lockfile = true # terraform apply中はロックファイルが作成されて競合を防ぐことができる。DynamoDBの代わり
  }
}

# --------------------------
# Provider
# --------------------------
provider "aws" {
  profile = "terraform"
  region  = "ap-northeast-1"
  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
  allowed_account_ids = [
    var.allowed_account_id
  ]
}