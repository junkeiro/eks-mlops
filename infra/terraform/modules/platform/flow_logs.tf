resource "aws_flow_log" "mexico_s3" {
  count = var.environment == "prd" ? 1 : 0

  log_destination_type = "s3"
  log_destination      = aws_s3_bucket.flow_logs[0].arn
  traffic_type         = "ALL"
  vpc_id               = aws_vpc.mexico.id

  tags = local.merged_tags
}

resource "aws_cloudwatch_log_group" "mexico_flow_reject" {
  count             = var.environment != "prd" ? 1 : 0
  name              = "/vpc/${local.name_prefix}-reject"
  retention_in_days = 30
  tags              = local.merged_tags
}

resource "aws_flow_log" "mexico_cw_reject" {
  count = var.environment != "prd" ? 1 : 0

  log_destination_type = "cloud-watch-logs"
  log_destination      = aws_cloudwatch_log_group.mexico_flow_reject[0].arn
  iam_role_arn         = aws_iam_role.flow_logs_cw[0].arn
  traffic_type         = "REJECT"
  vpc_id               = aws_vpc.mexico.id

  tags = local.merged_tags
}

resource "aws_iam_role" "flow_logs_cw" {
  count = var.environment != "prd" ? 1 : 0
  name  = "${local.name_prefix}-vpc-flow-logs-cw"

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

resource "aws_iam_role_policy" "flow_logs_cw" {
  count = var.environment != "prd" ? 1 : 0
  name  = "cw"
  role  = aws_iam_role.flow_logs_cw[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogGroups", "logs:DescribeLogStreams"]
      Resource = "${aws_cloudwatch_log_group.mexico_flow_reject[0].arn}:*"
    }]
  })
}