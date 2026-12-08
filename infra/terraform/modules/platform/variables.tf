variable "environment" {
  type        = string
  description = "dev, stg, or prd"
}

variable "aws_region" {
  type        = string
  default     = "mx-central-1"
  description = "Mexico Central — primary region"
}

variable "gpu_region" {
  type        = string
  default     = "us-east-2"
  description = "Ohio — GPU VPC region"
}

variable "vpc_cidr" {
  type        = string
  description = "Mexico VPC CIDR"
}

variable "gpu_vpc_cidr" {
  type        = string
  default     = "10.64.0.0/16"
  description = "Ohio GPU VPC CIDR when enable_gpu"
}

variable "az_count" {
  type        = number
  description = "Mexico AZ count (2 dev/stg, 3 prd)"
}

variable "gpu_az_count" {
  type        = number
  default     = 2
  description = "Ohio AZ count for prd GPU baselines"
}

variable "enable_gpu" {
  type        = bool
  description = "Create Ohio GPU VPC, peering, GPU EKS"
}

variable "enable_secret_rotation" {
  type        = bool
  description = "Secrets Manager rotation (false dev)"
}

variable "eks_cluster_name" {
  type        = string
  description = "Mexico CPU EKS cluster name"
}

variable "tags" {
  type        = map(string)
  default     = {}
  description = "Common resource tags"
}

variable "flow_logs_retention_days" {
  type        = number
  default     = 365
  description = "Prd VPC flow log S3 retention minimum"
}

variable "flow_logs_standard_days" {
  type        = number
  default     = 90
  description = "Days in S3 Standard before Glacier transition"
}