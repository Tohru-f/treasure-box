# --------------------------
# Variables
# --------------------------
variable "project" {
  type        = string
  description = "Project(application) name"

  validation {
    condition     = var.project == "treasure-box"
    error_message = "project must be treasure-box"
  }
}

variable "environment" {
  type        = string
  description = "this variable must be development, test, or production"

  validation {
    condition     = contains(["development", "test", "production"], var.environment)
    error_message = "environment must be development, test, or production"
  }
}

variable "domain" {
  type        = string
  description = "application's domain name"

  validation {
    condition     = var.domain == "treasure-box.dev"
    error_message = "domain must be treasure-box.dev"
  }
}

variable "frontend_image_tag" {
  type        = string
  description = "ECR image tag for frontend"
}

variable "backend_image_tag" {
  type        = string
  description = "ECR image tag for backend"
}

variable "allowed_account_id" {
  type      = string
  sensitive = true
}

variable "region" {
  type = string
}

variable "email_address" {
  type        = string
  description = "アラーム通知先のメールアドレス"
  sensitive   = true
}