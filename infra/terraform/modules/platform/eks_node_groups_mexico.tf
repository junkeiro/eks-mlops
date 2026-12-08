resource "aws_iam_role" "eks_node_mexico" {
  name = "${local.name_prefix}-eks-node-mx"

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

resource "aws_iam_role_policy_attachment" "eks_node_mexico_worker" {
  role       = aws_iam_role.eks_node_mexico.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
}

resource "aws_iam_role_policy_attachment" "eks_node_mexico_cni" {
  role       = aws_iam_role.eks_node_mexico.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
}

resource "aws_iam_role_policy_attachment" "eks_node_mexico_ecr" {
  role       = aws_iam_role.eks_node_mexico.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

resource "aws_eks_node_group" "cpu_system" {
  cluster_name    = aws_eks_cluster.mexico.name
  node_group_name = "${local.name_prefix}-cpu-system"
  node_role_arn   = aws_iam_role.eks_node_mexico.arn
  subnet_ids      = aws_subnet.agents[*].id
  instance_types  = ["m6i.large"]

  scaling_config {
    min_size     = local.cpu_system_min[var.environment]
    max_size     = max(var.az_count * 2, local.cpu_system_min[var.environment])
    desired_size = local.cpu_system_min[var.environment]
  }

  capacity_type = "ON_DEMAND"

  labels = {
    "platino.io/node-pool"     = "cpu-system"
    "platino.io/capacity-type" = "on-demand"
  }

  tags = local.merged_tags

  depends_on = [
    aws_iam_role_policy_attachment.eks_node_mexico_worker,
    aws_iam_role_policy_attachment.eks_node_mexico_cni,
    aws_iam_role_policy_attachment.eks_node_mexico_ecr,
  ]
}

resource "aws_eks_node_group" "cpu_apps" {
  cluster_name    = aws_eks_cluster.mexico.name
  node_group_name = "${local.name_prefix}-cpu-apps"
  node_role_arn   = aws_iam_role.eks_node_mexico.arn
  subnet_ids      = aws_subnet.agents[*].id
  instance_types  = ["m6i.xlarge"]

  scaling_config {
    min_size     = local.cpu_apps_min[var.environment]
    max_size     = 12
    desired_size = local.cpu_apps_min[var.environment]
  }

  capacity_type = "ON_DEMAND"

  labels = {
    "platino.io/node-pool"     = "cpu-apps"
    "platino.io/capacity-type" = "on-demand"
  }

  tags = local.merged_tags

  depends_on = [aws_eks_node_group.cpu_system]
}