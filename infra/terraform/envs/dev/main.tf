module "platform" {
  source = "../../modules/platform"

  providers = {
    aws     = aws
    aws.gpu = aws.gpu
  }

  environment            = "dev"
  aws_region             = var.aws_region
  gpu_region             = var.gpu_region
  vpc_cidr               = var.vpc_cidr
  az_count               = 2
  enable_gpu             = false
  enable_secret_rotation = false
  eks_cluster_name       = "platino-dev-mx"
  tags = {
    CostCenter = "ai-platform"
  }
}