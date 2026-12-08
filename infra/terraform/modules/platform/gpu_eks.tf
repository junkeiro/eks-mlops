resource "aws_iam_role" "gpu_eks" {
  count = var.enable_gpu ? 1 : 0
  name  = "${local.name_prefix}-gpu-eks-cluster"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "eks.amazonaws.com" }
    }]
  })

  tags = local.merged_tags
}

resource "aws_iam_role_policy_attachment" "gpu_eks_policy" {
  count      = var.enable_gpu ? 1 : 0
  role       = aws_iam_role.gpu_eks[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

resource "aws_eks_cluster" "gpu" {
  count    = var.enable_gpu ? 1 : 0
  provider = aws.gpu
  name     = "${var.eks_cluster_name}-gpu"
  role_arn = aws_iam_role.gpu_eks[0].arn
  version  = "1.29"

  vpc_config {
    subnet_ids              = aws_subnet.gpu[*].id
    endpoint_private_access = true
    endpoint_public_access  = false
  }

  tags = local.merged_tags

  depends_on = [aws_iam_role_policy_attachment.gpu_eks_policy]
}

resource "aws_eks_pod_identity_association" "vllm" {
  count           = var.enable_gpu ? 1 : 0
  provider        = aws.gpu
  cluster_name    = aws_eks_cluster.gpu[0].name
  namespace       = "inference"
  service_account = "vllm"
  role_arn        = aws_iam_role.vllm_pod_identity[0].arn
}