resource "aws_subnet" "public" {
  count                   = var.az_count
  vpc_id                  = aws_vpc.mexico.id
  availability_zone       = data.aws_availability_zones.mexico.names[count.index]
  cidr_block              = cidrsubnet(var.vpc_cidr, 4, count.index)
  map_public_ip_on_launch = true
  tags                    = merge(local.merged_tags, { Name = "${local.name_prefix}-public-${count.index}", Tier = "public" })
}

resource "aws_subnet" "firewall" {
  count             = var.az_count
  vpc_id            = aws_vpc.mexico.id
  availability_zone = data.aws_availability_zones.mexico.names[count.index]
  cidr_block        = cidrsubnet(var.vpc_cidr, 4, count.index + 8)
  tags              = merge(local.merged_tags, { Name = "${local.name_prefix}-firewall-${count.index}", Tier = "firewall" })
}

resource "aws_subnet" "gateway" {
  count             = var.az_count
  vpc_id            = aws_vpc.mexico.id
  availability_zone = data.aws_availability_zones.mexico.names[count.index]
  cidr_block        = cidrsubnet(var.vpc_cidr, 4, count.index + 16)
  tags              = merge(local.merged_tags, { Name = "${local.name_prefix}-gateway-${count.index}", Tier = "gateway" })
}

resource "aws_subnet" "rotation" {
  count             = var.az_count
  vpc_id            = aws_vpc.mexico.id
  availability_zone = data.aws_availability_zones.mexico.names[count.index]
  cidr_block        = cidrsubnet(var.vpc_cidr, 4, count.index + 24)
  tags              = merge(local.merged_tags, { Name = "${local.name_prefix}-rotation-${count.index}", Tier = "rotation" })
}

resource "aws_subnet" "agents" {
  count             = var.az_count
  vpc_id            = aws_vpc.mexico.id
  availability_zone = data.aws_availability_zones.mexico.names[count.index]
  cidr_block        = cidrsubnet(var.vpc_cidr, 4, count.index + 32)
  tags              = merge(local.merged_tags, { Name = "${local.name_prefix}-agents-${count.index}", Tier = "agents" })
}

resource "aws_subnet" "data" {
  count             = var.az_count
  vpc_id            = aws_vpc.mexico.id
  availability_zone = data.aws_availability_zones.mexico.names[count.index]
  cidr_block        = cidrsubnet(var.vpc_cidr, 4, count.index + 40)
  tags              = merge(local.merged_tags, { Name = "${local.name_prefix}-data-${count.index}", Tier = "data" })
}

resource "aws_subnet" "endpoints" {
  count             = var.az_count
  vpc_id            = aws_vpc.mexico.id
  availability_zone = data.aws_availability_zones.mexico.names[count.index]
  cidr_block        = cidrsubnet(var.vpc_cidr, 4, count.index + 48)
  tags              = merge(local.merged_tags, { Name = "${local.name_prefix}-endpoints-${count.index}", Tier = "endpoints" })
}

resource "aws_eip" "nat" {
  count  = var.az_count
  domain = "vpc"
  tags   = merge(local.merged_tags, { Name = "${local.name_prefix}-nat-eip-${count.index}" })
}

resource "aws_nat_gateway" "per_az" {
  count         = var.az_count
  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id
  tags          = merge(local.merged_tags, { Name = "${local.name_prefix}-nat-${count.index}" })

  depends_on = [aws_internet_gateway.mexico]
}