resource "aws_vpc" "mexico" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.merged_tags, { Name = "${local.name_prefix}-vpc-mx" })
}

resource "aws_internet_gateway" "mexico" {
  vpc_id = aws_vpc.mexico.id
  tags   = merge(local.merged_tags, { Name = "${local.name_prefix}-igw" })
}