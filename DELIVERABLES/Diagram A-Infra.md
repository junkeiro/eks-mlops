# Diagram A — Cloud, VPC, private subnets, egress (Part 1)

Part 1 topology: Mexico `mx-central-1` CPU platform, Ohio `us-east-2` GPU VPC (stg/prd), VPC peering, per-AZ Network Firewall + NAT, gateway-only inference peering.

## Accounts and peering

```mermaid
flowchart TB
  subgraph devAccount [DevAccount]
    devMx[MexicoVpc_mx-central-1]
    devState[StateS3_mx-central-1]
  end
  subgraph stgAccount [StgAccount]
    stgMx[MexicoVpc_mx-central-1]
    stgGpu[GpuVpc_Ohio]
    stgState[StateS3_mx-central-1]
    stgMx -->|VPC_peering| stgGpu
  end
  subgraph prdAccount [PrdAccount]
    prdMx[MexicoVpc_mx-central-1]
    prdGpu[GpuVpc_Ohio_2AZ]
    prdState[StateS3_mx-central-1]
    prdMx -->|VPC_peering| prdGpu
  end
  devMx -.-> devState
  stgMx -.-> stgState
  prdMx -.-> prdState
```

## Traffic paths (prd Mexico AzA / AzB)

```mermaid
flowchart TB
  subgraph AzA [AzA_Mexico]
    gwA[gateway_AzA]
    fwA[firewall_AzA]
    natA[NAT_AzA]
    igwA[IGW]
    gwA -->|PathFrontier| fwA --> natA --> igwA
  end
  subgraph AzB [AzB_Mexico]
    gwB[gateway_AzB]
    fwB[firewall_AzB]
    natB[NAT_AzB]
    igwB[IGW]
    gwB -->|PathFrontier| fwB --> natB --> igwB
  end
  subgraph Frontier [Frontier]
    ext[External_LLM_API]
  end
  subgraph Ohio [Ohio_GPU]
    vllmA[gpu_baseline_a_TLS_8000]
    vllmB[gpu_baseline_b_TLS_8000]
  end
  igwA --> ext
  igwB --> ext
  gwA -->|PathInference_peering| vllmA
  gwB -->|PathInference_peering| vllmB
```

See [infra/PLANS/001-InfraSetUp.md](../infra/PLANS/001-InfraSetUp.md) Diagram 3 for per-subnet inventory. Working Terraform: [infra/terraform/](../infra/terraform/).

**Note:** The Ohio internal NLB for vLLM is **not** created in Terraform; Kubernetes (AWS Load Balancer Controller) provisions it on GPU subnets tagged `kubernetes.io/role/internal-elb` ([006](../infra/PLANS/006-InfraEksNodePoolsAndIdentity.md)).