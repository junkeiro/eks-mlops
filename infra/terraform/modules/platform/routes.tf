resource "aws_route_table" "public" {
  count  = var.az_count
  vpc_id = aws_vpc.mexico.id
  tags   = merge(local.merged_tags, { Name = "${local.name_prefix}-rt-public-${count.index}" })
}

resource "aws_route" "public_igw" {
  count                  = var.az_count
  route_table_id         = aws_route_table.public[count.index].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.mexico.id
}

resource "aws_route_table_association" "public" {
  count          = var.az_count
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public[count.index].id
}

resource "aws_route_table" "firewall" {
  count  = var.az_count
  vpc_id = aws_vpc.mexico.id
  tags   = merge(local.merged_tags, { Name = "${local.name_prefix}-rt-firewall-${count.index}" })
}

resource "aws_route" "firewall_nat" {
  count                  = var.az_count
  route_table_id         = aws_route_table.firewall[count.index].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.per_az[count.index].id
}

resource "aws_route_table_association" "firewall" {
  count          = var.az_count
  subnet_id      = aws_subnet.firewall[count.index].id
  route_table_id = aws_route_table.firewall[count.index].id
}

resource "aws_route_table" "inspected_egress" {
  count  = var.az_count
  vpc_id = aws_vpc.mexico.id
  tags   = merge(local.merged_tags, { Name = "${local.name_prefix}-rt-inspected-${count.index}" })
}

resource "aws_route" "inspected_to_firewall" {
  count                  = var.environment == "prd" ? var.az_count : 0
  route_table_id         = aws_route_table.inspected_egress[count.index].id
  destination_cidr_block = "0.0.0.0/0"
  vpc_endpoint_id = tolist(
    aws_networkfirewall_firewall.per_az[count.index].firewall_status[0].sync_states[0].attachment
  )[0].endpoint_id
}

resource "aws_route" "inspected_to_nat" {
  count                  = var.environment == "prd" ? 0 : var.az_count
  route_table_id         = aws_route_table.inspected_egress[count.index].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.per_az[count.index].id
}

resource "aws_route_table_association" "gateway" {
  count          = var.az_count
  subnet_id      = aws_subnet.gateway[count.index].id
  route_table_id = aws_route_table.inspected_egress[count.index].id
}

resource "aws_route_table_association" "agents" {
  count          = var.az_count
  subnet_id      = aws_subnet.agents[count.index].id
  route_table_id = aws_route_table.inspected_egress[count.index].id
}

resource "aws_route_table" "private_no_nat" {
  count  = var.az_count
  vpc_id = aws_vpc.mexico.id
  tags   = merge(local.merged_tags, { Name = "${local.name_prefix}-rt-private-${count.index}" })
}

resource "aws_route_table_association" "rotation" {
  count          = var.az_count
  subnet_id      = aws_subnet.rotation[count.index].id
  route_table_id = aws_route_table.private_no_nat[count.index].id
}

resource "aws_route_table_association" "data" {
  count          = var.az_count
  subnet_id      = aws_subnet.data[count.index].id
  route_table_id = aws_route_table.private_no_nat[count.index].id
}

resource "aws_route_table_association" "endpoints" {
  count          = var.az_count
  subnet_id      = aws_subnet.endpoints[count.index].id
  route_table_id = aws_route_table.private_no_nat[count.index].id
}

resource "aws_route" "gateway_to_gpu" {
  count                     = var.enable_gpu ? var.az_count : 0
  route_table_id            = aws_route_table.inspected_egress[count.index].id
  destination_cidr_block    = var.gpu_vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.mx_gpu[0].id
}