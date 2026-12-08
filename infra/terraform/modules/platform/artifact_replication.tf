resource "aws_s3_bucket" "model_artifacts" {
  bucket = "${local.name_prefix}-model-artifacts-${var.aws_region}"
  tags   = local.merged_tags
}

resource "aws_s3_bucket_server_side_encryption_configuration" "model_artifacts" {
  bucket = aws_s3_bucket.model_artifacts.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.platform.arn
    }
  }
}

resource "aws_s3_bucket" "model_artifacts_gpu" {
  count    = var.enable_gpu ? 1 : 0
  provider = aws.gpu
  bucket   = "${local.name_prefix}-model-artifacts-${var.gpu_region}"
  tags     = local.merged_tags
}

resource "aws_s3_bucket_replication_configuration" "artifacts_crr" {
  count  = var.enable_gpu ? 1 : 0
  bucket = aws_s3_bucket.model_artifacts.id
  role   = aws_iam_role.replication[0].arn

  rule {
    id     = "to-ohio-gpu"
    status = "Enabled"

    destination {
      bucket        = aws_s3_bucket.model_artifacts_gpu[0].arn
      storage_class = "STANDARD"
    }
  }

  depends_on = [aws_s3_bucket_versioning.model_artifacts]
}

resource "aws_s3_bucket_versioning" "model_artifacts" {
  bucket = aws_s3_bucket.model_artifacts.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_iam_role" "replication" {
  count = var.enable_gpu ? 1 : 0
  name  = "${local.name_prefix}-s3-replication"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "s3.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = local.merged_tags
}