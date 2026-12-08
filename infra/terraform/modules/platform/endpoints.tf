resource "aws_security_group" "vpc_endpoints" {
  name        = "${local.name_prefix}-vpc-endpoints"
  description = "Scoped interface endpoint access"
  vpc_id      = aws_vpc.mexico.id

  tags = local.merged_tags
}

resource "aws_security_group_rule" "sm_from_gateway_rotation" {
  count             = var.az_count
  type              = "ingress"
  from_port         = 443
  to_port           = 443
  protocol          = "tcp"
  security_group_id = aws_security_group.vpc_endpoints.id
  cidr_blocks = [
    aws_subnet.gateway[count.index].cidr_block,
    aws_subnet.rotation[count.index].cidr_block
  ]
}

resource "aws_vpc_endpoint" "secretsmanager" {
  vpc_id              = aws_vpc.mexico.id
  service_name        = "com.amazonaws.${var.aws_region}.secretsmanager"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = aws_subnet.endpoints[*].id
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true

  tags = merge(local.merged_tags, { Name = "${local.name_prefix}-sm-endpoint" })
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id       = aws_vpc.mexico.id
  service_name = "com.amazonaws.${var.aws_region}.s3"
  tags         = merge(local.merged_tags, { Name = "${local.name_prefix}-s3-gateway" })
}

resource "aws_vpc_endpoint_route_table_association" "s3_inspected" {
  count           = var.az_count
  route_table_id  = aws_route_table.inspected_egress[count.index].id
  vpc_endpoint_id = aws_vpc_endpoint.s3.id
}