locals {
  name_prefix = "platino-${var.environment}"

  tiers = ["public", "firewall", "gateway", "rotation", "agents", "data", "endpoints"]

  tier_newbits = {
    public    = 4
    firewall  = 4
    gateway   = 4
    rotation  = 4
    agents    = 4
    data      = 4
    endpoints = 4
  }

  merged_tags = merge(var.tags, {
    Environment = var.environment
    Platform    = "almacenes-platino"
  })

  cpu_system_min = {
    dev = 1
    stg = 1
    prd = 2
  }
  cpu_apps_min = {
    dev = 1
    stg = 2
    prd = 2
  }

  gpu_taint = {
    key    = "nvidia.com/gpu"
    value  = "true"
    effect = "NO_SCHEDULE"
  }
}

data "aws_availability_zones" "mexico" {
  state = "available"
}

data "aws_availability_zones" "gpu" {
  provider = aws.gpu
  state    = "available"
}