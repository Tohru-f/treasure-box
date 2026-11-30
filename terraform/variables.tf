# --------------------------
# Variables
# --------------------------
variable "project" {
  type = string
}

variable "environment" {
  type = string
}

variable "domain" {
  type = string
}

variable "frontend_image_tag" {
  type = string
  # default     = "latest"
  default     = "node-second" # 暫定的な処置
  description = "ECR image tag for frontend"
}

variable "backend_image_tag" {
  type = string
  # default     = "latest"
  default     = "rails-fourth" # 暫定的な処置
  description = "ECR image tag for backend"
}

variable "allowed_account_id" {
  type      = string
  sensitive = true
}

variable "secret_key_base" {
  type      = string
  sensitive = true
}