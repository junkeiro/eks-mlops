resource "aws_sns_topic" "sre_page" {
  name = "${local.name_prefix}-sre-page"
  tags = local.merged_tags
}

resource "aws_iam_role" "adot_pod_identity" {
  name = "${local.name_prefix}-adot-collector"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })

  tags = local.merged_tags
}

resource "aws_iam_role_policy" "adot_xray" {
  name = "${local.name_prefix}-adot-xray"
  role = aws_iam_role.adot_pod_identity.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "xray:PutTraceSegments",
        "xray:PutTelemetryRecords"
      ]
      Resource = "*"
      Condition = {
        StringEquals = {
          "aws:RequestedRegion" = var.aws_region
        }
      }
    }]
  })
}

resource "aws_eks_pod_identity_association" "adot" {
  cluster_name    = aws_eks_cluster.mexico.name
  namespace       = "observability"
  service_account = "adot-collector"
  role_arn        = aws_iam_role.adot_pod_identity.arn
}

resource "aws_eks_addon" "vpc_cni_network_policy" {
  cluster_name = aws_eks_cluster.mexico.name
  addon_name   = "vpc-cni"

  configuration_values = jsonencode({
    env = {
      ENABLE_NETWORK_POLICY = "true"
    }
  })

  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
}

resource "aws_eks_addon" "pod_identity_agent_mexico" {
  cluster_name                = aws_eks_cluster.mexico.name
  addon_name                  = "eks-pod-identity-agent"
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
}