variable "aws_region" {
  type    = string
  default = "mx-central-1"
}

variable "gpu_region" {
  type    = string
  default = "us-east-2"
}

variable "backend_region" {
  type        = string
  description = "S3 state bucket region — must be mx-central-1"
  default     = "mx-central-1"

  validation {
    condition     = var.backend_region == "mx-central-1"
    error_message = "Remote state bucket must be in mx-central-1 (LFPDPPP / project contract)."
  }
}

variable "provisioner_role_arn" {
  type        = string
  default     = ""
  description = "OIDC-fed Terraform role; empty for local validate only"
}

variable "vpc_cidr" {
  type    = string
  default = "10.50.0.0/16"
}