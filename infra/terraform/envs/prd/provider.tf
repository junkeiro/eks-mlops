terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.40"
    }
  }
}

provider "aws" {
  region = var.aws_region

  dynamic "assume_role" {
    for_each = var.provisioner_role_arn != "" ? [1] : []
    content {
      role_arn = var.provisioner_role_arn
    }
  }

  default_tags {
    tags = {
      Environment = "prd"
      ManagedBy   = "terraform"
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