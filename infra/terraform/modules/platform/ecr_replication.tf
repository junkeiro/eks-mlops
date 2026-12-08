resource "aws_ecr_repository" "vllm" {
  name = "vllm/inference"
  tags = local.merged_tags
}

resource "aws_ecr_replication_configuration" "vllm" {
  count = var.enable_gpu ? 1 : 0

  replication_configuration {
    rule {
      destination {
        region      = var.gpu_region
        registry_id = data.aws_caller_identity.current.account_id
      }
      repository_filter {
        filter      = "vllm"
        filter_type = "PREFIX_MATCH"
      }
    }
  }
}

data "aws_caller_identity" "current" {}