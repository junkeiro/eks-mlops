resource "aws_kms_key" "platform" {
  description             = "${local.name_prefix} platform CMK"
  deletion_window_in_days = 30
  enable_key_rotation     = true
  tags                    = local.merged_tags
}

resource "aws_kms_alias" "platform" {
  name          = "alias/${local.name_prefix}-platform"
  target_key_id = aws_kms_key.platform.key_id
}