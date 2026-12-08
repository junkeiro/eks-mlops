module "platform" {
  source = "../../modules/platform"

  providers = {
    aws     = aws
    aws.gpu = aws.gpu
  }

  environment            = "stg"
  aws_region             = var.aws_region
  gpu_region             = var.gpu_region
  vpc_cidr               = var.vpc_cidr
  gpu_vpc_cidr           = "10.64.0.0/16"
  az_count               = 2
  gpu_az_count           = 1
  enable_gpu             = true
  enable_secret_rotation = true
  eks_cluster_name       = "platino-stg-mx"
  tags = {
    CostCenter = "ai-platform"
  }
}