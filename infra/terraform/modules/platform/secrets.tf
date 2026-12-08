resource "aws_secretsmanager_secret" "platform_internal" {
  name       = "${local.name_prefix}/platform-internal"
  kms_key_id = aws_kms_key.platform.arn
  tags       = local.merged_tags
}

resource "aws_secretsmanager_secret_rotation" "platform" {
  count               = var.enable_secret_rotation ? 1 : 0
  secret_id           = aws_secretsmanager_secret.platform_internal.id
  rotation_lambda_arn = aws_lambda_function.rotation[0].arn

  rotation_rules {
    automatically_after_days = 30
  }
}

resource "aws_lambda_function" "rotation" {
  count         = var.enable_secret_rotation ? 1 : 0
  function_name = "${local.name_prefix}-secret-rotation"
  role          = aws_iam_role.rotation_lambda.arn
  handler       = "index.handler"
  runtime       = "python3.12"
  timeout       = 30

  filename         = "${path.module}/rotation_lambda.zip"
  source_code_hash = filebase64sha256("${path.module}/rotation_lambda.zip")

  environment {
    variables = {
      LOG_LEVEL = "INFO"
    }
  }

  tags = local.merged_tags

  depends_on = [aws_cloudwatch_log_data_protection_policy.rotation]
}

resource "aws_cloudwatch_log_group" "rotation" {
  count             = var.enable_secret_rotation ? 1 : 0
  name              = "/aws/lambda/${local.name_prefix}-secret-rotation"
  retention_in_days = 30
  tags              = local.merged_tags
}

resource "aws_cloudwatch_log_data_protection_policy" "rotation" {
  count          = var.enable_secret_rotation ? 1 : 0
  log_group_name = aws_cloudwatch_log_group.rotation[0].name
  policy_document = jsonencode({
    Name        = "mask-credentials"
    Description = "Mask secret material in rotation logs"
    Version     = "2021-06-01"
    Configuration = {
      CustomDataIdentifier = [{
        Name  = "SecretString"
        Regex = "(?i)secret|password|token"
      }]
    }
    Statement = [{
      Sid            = "mask"
      DataIdentifier = ["SecretString"]
      Operation = {
        Audit = {
          FindingsDestination = {}
        }
        Deidentify = {
          MaskConfig = {}
        }
      }
    }]
  })
}