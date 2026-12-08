resource "aws_eks_cluster" "mexico" {
  name     = var.eks_cluster_name
  role_arn = aws_iam_role.eks_cluster.arn
  version  = "1.29"

  vpc_config {
    subnet_ids              = aws_subnet.agents[*].id
    endpoint_private_access = true
    endpoint_public_access  = false
  }

  tags = local.merged_tags

  depends_on = [aws_iam_role_policy_attachment.eks_cluster_policy]
}

resource "aws_eks_pod_identity_association" "gateway" {
  cluster_name    = aws_eks_cluster.mexico.name
  namespace       = "llm-gateway"
  service_account = "llm-gateway"
  role_arn        = aws_iam_role.gateway_pod_identity.arn
}