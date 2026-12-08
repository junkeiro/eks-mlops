resource "aws_iam_role" "eks_node_gpu" {
  count = var.enable_gpu ? 1 : 0
  name  = "${local.name_prefix}-eks-node-gpu"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })

  tags = local.merged_tags
}

resource "aws_iam_role_policy_attachment" "eks_node_gpu_worker" {
  count      = var.enable_gpu ? 1 : 0
  role       = aws_iam_role.eks_node_gpu[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
}

resource "aws_iam_role_policy_attachment" "eks_node_gpu_cni" {
  count      = var.enable_gpu ? 1 : 0
  role       = aws_iam_role.eks_node_gpu[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
}

resource "aws_iam_role_policy_attachment" "eks_node_gpu_ecr" {
  count      = var.enable_gpu ? 1 : 0
  role       = aws_iam_role.eks_node_gpu[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

resource "aws_eks_node_group" "gpu_system" {
  count           = var.enable_gpu ? 1 : 0
  provider        = aws.gpu
  cluster_name    = aws_eks_cluster.gpu[0].name
  node_group_name = "${local.name_prefix}-gpu-system"
  node_role_arn   = aws_iam_role.eks_node_gpu[0].arn
  subnet_ids      = aws_subnet.gpu[*].id
  instance_types  = ["m6i.large"]

  scaling_config {
    min_size     = 1
    max_size     = 2
    desired_size = 1
  }

  capacity_type = "ON_DEMAND"

  labels = {
    "platino.io/node-pool"     = "gpu-system"
    "platino.io/capacity-type" = "on-demand"
  }

  tags = local.merged_tags

  depends_on = [
    aws_iam_role_policy_attachment.eks_node_gpu_worker,
    aws_iam_role_policy_attachment.eks_node_gpu_cni,
    aws_iam_role_policy_attachment.eks_node_gpu_ecr,
  ]
}

resource "aws_eks_node_group" "gpu_baseline_a" {
  count           = var.enable_gpu && var.environment == "prd" ? 1 : 0
  provider        = aws.gpu
  cluster_name    = aws_eks_cluster.gpu[0].name
  node_group_name = "${local.name_prefix}-gpu-baseline-a"
  node_role_arn   = aws_iam_role.eks_node_gpu[0].arn
  subnet_ids      = [aws_subnet.gpu[0].id]
  instance_types  = ["g6.xlarge"]

  scaling_config {
    min_size     = 1
    max_size     = 1
    desired_size = 1
  }

  capacity_type = "ON_DEMAND"

  labels = {
    "platino.io/node-pool"     = "gpu-baseline"
    "platino.io/capacity-type" = "on-demand"
    "platino.io/zone"          = "a"
  }

  taint {
    key    = local.gpu_taint.key
    value  = local.gpu_taint.value
    effect = local.gpu_taint.effect
  }

  tags = local.merged_tags

  depends_on = [aws_eks_node_group.gpu_system]
}

resource "aws_eks_node_group" "gpu_baseline_b" {
  count           = var.enable_gpu && var.environment == "prd" && var.gpu_az_count >= 2 ? 1 : 0
  provider        = aws.gpu
  cluster_name    = aws_eks_cluster.gpu[0].name
  node_group_name = "${local.name_prefix}-gpu-baseline-b"
  node_role_arn   = aws_iam_role.eks_node_gpu[0].arn
  subnet_ids      = [aws_subnet.gpu[1].id]
  instance_types  = ["g6.xlarge"]

  scaling_config {
    min_size     = 1
    max_size     = 1
    desired_size = 1
  }

  capacity_type = "ON_DEMAND"

  labels = {
    "platino.io/node-pool"     = "gpu-baseline"
    "platino.io/capacity-type" = "on-demand"
    "platino.io/zone"          = "b"
  }

  taint {
    key    = local.gpu_taint.key
    value  = local.gpu_taint.value
    effect = local.gpu_taint.effect
  }

  tags = local.merged_tags

  depends_on = [aws_eks_node_group.gpu_system]
}

resource "aws_eks_node_group" "gpu_baseline_stg" {
  count           = var.enable_gpu && var.environment == "stg" ? 1 : 0
  provider        = aws.gpu
  cluster_name    = aws_eks_cluster.gpu[0].name
  node_group_name = "${local.name_prefix}-gpu-baseline"
  node_role_arn   = aws_iam_role.eks_node_gpu[0].arn
  subnet_ids      = [aws_subnet.gpu[0].id]
  instance_types  = ["g6.xlarge"]

  scaling_config {
    min_size     = 1
    max_size     = 1
    desired_size = 1
  }

  capacity_type = "ON_DEMAND"

  labels = {
    "platino.io/node-pool"     = "gpu-baseline"
    "platino.io/capacity-type" = "on-demand"
    "platino.io/zone"          = "a"
  }

  taint {
    key    = local.gpu_taint.key
    value  = local.gpu_taint.value
    effect = local.gpu_taint.effect
  }

  tags = local.merged_tags

  depends_on = [aws_eks_node_group.gpu_system]
}

resource "aws_eks_node_group" "gpu_burst" {
  count           = var.enable_gpu && var.environment == "prd" ? 1 : 0
  provider        = aws.gpu
  cluster_name    = aws_eks_cluster.gpu[0].name
  node_group_name = "${local.name_prefix}-gpu-burst"
  node_role_arn   = aws_iam_role.eks_node_gpu[0].arn
  subnet_ids      = aws_subnet.gpu[*].id
  instance_types  = ["g6.xlarge"]

  scaling_config {
    min_size     = 0
    max_size     = 2
    desired_size = 0
  }

  capacity_type = "SPOT"

  labels = {
    "platino.io/node-pool"     = "gpu-burst"
    "platino.io/capacity-type" = "spot"
  }

  taint {
    key    = local.gpu_taint.key
    value  = local.gpu_taint.value
    effect = local.gpu_taint.effect
  }

  tags = local.merged_tags

  depends_on = [aws_eks_node_group.gpu_baseline_b]
}