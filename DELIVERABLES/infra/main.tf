# Starter excerpt (Part 1) — canonical env roots under ../../infra/terraform/envs/
#
# Prod behavior surfaced here (full logic in modules/platform):
# - Mexico: 3 AZ, tiered VPC (firewall/NAT inspected egress), private EKS platino-prd-mx
# - Ohio: 2 AZ GPU VPC (enable_gpu), peering from gateway subnets only, private GPU EKS
# - Secrets: rotation on (Lambda write); gateway Pod Identity read-only
# - State: S3 backend in mx-central-1; CI uses GitHub OIDC → provisioner_role_arn (no static keys)

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.40"
    }
  }
  backend "s3" {}
}

variable "aws_region" {
  type    = string
  default = "mx-central-1"
}

variable "gpu_region" {
  type    = string
  default = "us-east-2"
}

variable "backend_region" {
  type    = string
  default = "mx-central-1"

  validation {
    condition     = var.backend_region == "mx-central-1"
    error_message = "Remote state must stay in mx-central-1."
  }
}

variable "provisioner_role_arn" {
  type        = string
  default     = ""
  description = "GitHub OIDC → sts:AssumeRoleWithWebIdentity; empty for local terraform validate"
}

provider "aws" {
  region = var.aws_region

  dynamic "assume_role" {
    for_each = var.provisioner_role_arn != "" ? [1] : []
    content {
      role_arn = var.provisioner_role_arn
    }
  }
}

provider "aws" {
  alias  = "gpu"
  region = var.gpu_region

  dynamic "assume_role" {
    for_each = var.provisioner_role_arn != "" ? [1] : []
    content {
      role_arn = var.provisioner_role_arn
    }
  }
}

module "platform" {
  source = "../../infra/terraform/modules/platform"

  providers = {
    aws     = aws
    aws.gpu = aws.gpu
  }

  environment            = "prd"
  aws_region             = var.aws_region
  gpu_region             = var.gpu_region
  vpc_cidr               = "10.50.0.0/16"
  gpu_vpc_cidr           = "10.65.0.0/16"
  az_count               = 3
  gpu_az_count           = 2
  enable_gpu             = true
  enable_secret_rotation = true
  eks_cluster_name       = "platino-prd-mx"
  tags = {
    CostCenter = "ai-platform"
  }
}