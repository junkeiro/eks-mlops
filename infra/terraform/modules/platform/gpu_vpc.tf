resource "aws_vpc" "gpu" {
  count                = var.enable_gpu ? 1 : 0
  provider             = aws.gpu
  cidr_block           = var.gpu_vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = merge(local.merged_tags, { Name = "${local.name_prefix}-vpc-gpu" })
}

resource "aws_subnet" "gpu" {
  count             = var.enable_gpu ? var.gpu_az_count : 0
  provider          = aws.gpu
  vpc_id            = aws_vpc.gpu[0].id
  availability_zone = data.aws_availability_zones.gpu.names[count.index]
  cidr_block        = cidrsubnet(var.gpu_vpc_cidr, 4, count.index)
  tags = merge(local.merged_tags, {
    Name                              = "${local.name_prefix}-gpu-${count.index}"
    Tier                              = "gpu"
    "kubernetes.io/role/internal-elb" = "1"
  })
}

resource "aws_subnet" "gpu_endpoints" {
  count             = var.enable_gpu ? var.gpu_az_count : 0
  provider          = aws.gpu
  vpc_id            = aws_vpc.gpu[0].id
  availability_zone = data.aws_availability_zones.gpu.names[count.index]
  cidr_block        = cidrsubnet(var.gpu_vpc_cidr, 4, count.index + 8)
  tags              = merge(local.merged_tags, { Name = "${local.name_prefix}-gpu-ep-${count.index}", Tier = "endpoints" })
}

resource "aws_security_group" "gpu_vllm" {
  count       = var.enable_gpu ? 1 : 0
  provider    = aws.gpu
  name        = "${local.name_prefix}-vllm"
  description = "vLLM TLS 8000 from Mexico gateway subnets only"
  vpc_id      = aws_vpc.gpu[0].id
  tags        = local.merged_tags
}

resource "aws_security_group_rule" "vllm_from_gateway" {
  count             = var.enable_gpu ? var.az_count : 0
  provider          = aws.gpu
  type              = "ingress"
  from_port         = 8000
  to_port           = 8000
  protocol          = "tcp"
  security_group_id = aws_security_group.gpu_vllm[0].id
  cidr_blocks       = [aws_subnet.gateway[count.index].cidr_block]
}

resource "aws_route_table" "gpu" {
  count    = var.enable_gpu ? var.gpu_az_count : 0
  provider = aws.gpu
  vpc_id   = aws_vpc.gpu[0].id
  tags     = merge(local.merged_tags, { Name = "${local.name_prefix}-gpu-rt-${count.index}" })
}

resource "aws_route_table_association" "gpu" {
  count          = var.enable_gpu ? var.gpu_az_count : 0
  provider       = aws.gpu
  subnet_id      = aws_subnet.gpu[count.index].id
  route_table_id = aws_route_table.gpu[count.index].id
}

resource "aws_route" "gpu_to_gateway" {
  count                     = var.enable_gpu ? var.gpu_az_count * var.az_count : 0
  provider                  = aws.gpu
  route_table_id            = aws_route_table.gpu[floor(count.index / var.az_count)].id
  destination_cidr_block    = aws_subnet.gateway[count.index % var.az_count].cidr_block
  vpc_peering_connection_id = aws_vpc_peering_connection.mx_gpu[0].id
}