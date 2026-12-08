output "mexico_vpc_id" {
  value = aws_vpc.mexico.id
}

output "gateway_subnet_cidrs" {
  value = [for s in aws_subnet.gateway : s.cidr_block]
}

output "eks_cluster_name" {
  value = aws_eks_cluster.mexico.name
}

output "eks_cluster_endpoint" {
  value = aws_eks_cluster.mexico.endpoint
}

output "gpu_vpc_id" {
  value       = var.enable_gpu ? aws_vpc.gpu[0].id : null
  description = "Ohio GPU VPC when enabled"
}

output "gpu_eks_cluster_name" {
  value       = var.enable_gpu ? aws_eks_cluster.gpu[0].name : null
  description = "Ohio GPU EKS cluster when enabled"
}

output "model_artifacts_bucket_id" {
  value = aws_s3_bucket.model_artifacts.id
}

output "gpu_model_artifacts_bucket_id" {
  value       = var.enable_gpu ? aws_s3_bucket.model_artifacts_gpu[0].id : null
  description = "Ohio replica bucket for vLLM weights"
}

output "vllm_pod_identity_role_arn" {
  value       = var.enable_gpu ? aws_iam_role.vllm_pod_identity[0].arn : null
  description = "Pod Identity role for namespace inference / SA vllm"
}

output "vllm_service_account_name" {
  value       = var.enable_gpu ? "vllm" : null
  description = "Kubernetes ServiceAccount name wired to Pod Identity (005 contract)"
}

output "vllm_inference_namespace" {
  value       = var.enable_gpu ? "inference" : null
  description = "Namespace for vLLM Pod Identity association"
}

output "node_pool_labels" {
  value = {
    cpu_system   = { "platino.io/node-pool" = "cpu-system" }
    cpu_apps     = { "platino.io/node-pool" = "cpu-apps" }
    gpu_system   = { "platino.io/node-pool" = "gpu-system" }
    gpu_baseline = { "platino.io/node-pool" = "gpu-baseline" }
    gpu_burst    = { "platino.io/node-pool" = "gpu-burst" }
  }
  description = "nodeSelector labels for Part 2 manifests (005)"
}

output "gpu_taint" {
  value = {
    key    = local.gpu_taint.key
    value  = local.gpu_taint.value
    effect = local.gpu_taint.effect
  }
  description = "Toleration target for vLLM pods on Ohio GPU nodes"
}

output "sre_page_sns_topic_arn" {
  value       = aws_sns_topic.sre_page.arn
  description = "SNS topic for Alertmanager severity=page (mx-central-1)"
}

output "adot_pod_identity_role_arn" {
  value       = aws_iam_role.adot_pod_identity.arn
  description = "Pod Identity role for observability/adot-collector X-Ray export"
}