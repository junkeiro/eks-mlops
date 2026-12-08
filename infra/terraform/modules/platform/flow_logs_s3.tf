resource "aws_s3_bucket" "flow_logs" {
  count  = var.environment == "prd" ? 1 : 0
  bucket = "${local.name_prefix}-vpc-flow-logs-${var.aws_region}"

  tags = local.merged_tags
}

resource "aws_s3_bucket_lifecycle_configuration" "flow_logs" {
  count  = var.environment == "prd" ? 1 : 0
  bucket = aws_s3_bucket.flow_logs[0].id

  rule {
    id     = "pci-flow-logs"
    status = "Enabled"

    filter {}

    expiration {
      days = var.flow_logs_retention_days
    }

    transition {
      days          = var.flow_logs_standard_days
      storage_class = "GLACIER"
    }
  }
}

resource "aws_iam_role" "flow_logs" {
  count = var.environment == "prd" ? 1 : 0
  name  = "${local.name_prefix}-vpc-flow-logs"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "vpc-flow-logs.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = local.merged_tags
}

resource "aws_iam_role_policy" "flow_logs_s3" {
  count = var.environment == "prd" ? 1 : 0
  name  = "${local.name_prefix}-flow-logs-s3"
  role  = aws_iam_role.flow_logs[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "s3:PutObject",
        "s3:GetBucketAcl",
        "s3:ListBucket"
      ]
      Resource = [
        aws_s3_bucket.flow_logs[0].arn,
        "${aws_s3_bucket.flow_logs[0].arn}/*"
      ]
    }]
  })
}