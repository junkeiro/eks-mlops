resource "aws_vpc_peering_connection" "mx_gpu" {
  count       = var.enable_gpu ? 1 : 0
  vpc_id      = aws_vpc.mexico.id
  peer_vpc_id = aws_vpc.gpu[0].id
  peer_region = var.gpu_region
  auto_accept = false

  tags = merge(local.merged_tags, { Name = "${local.name_prefix}-mx-gpu-peer" })
}

resource "aws_vpc_peering_connection_accepter" "gpu" {
  count                     = var.enable_gpu ? 1 : 0
  provider                  = aws.gpu
  vpc_peering_connection_id = aws_vpc_peering_connection.mx_gpu[0].id
  auto_accept               = true

  tags = local.merged_tags
}