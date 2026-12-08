# Diagram B — Kubernetes cluster layout, CPU/GPU pools, vLLM, LLM Gateway (Part 2)

App-level view on [Diagram A](Diagram%20A-Infra.md) (VPC/peering). Working manifests: [k8s/](../k8s/).

## Clusters and node pools

```mermaid
flowchart TB
  subgraph mexicoCluster [Mexico_platino_env_mx]
    subgraph cpuSystem [cpu_system_ON_DEMAND]
      addons[cluster_addons]
    end
    subgraph cpuApps [cpu_apps_ON_DEMAND]
      gw[LLM_Gateway_2plus]
      lg[LangGraph_agents]
      vk[Valkey_cache]
    end
    subgraph devOnly [dev_only_inference_ns]
      mock[CPU_vLLM_mock]
    end
  end
  subgraph ohioCluster [Ohio_platino_env_mx_gpu_stg_prd]
    subgraph gpuSystem [gpu_system_ON_DEMAND]
      kedaOp[KEDA_on_Ohio]
      prom[Prometheus_scrape_vLLM]
    end
    subgraph gpuBaseline [gpu_baseline_ON_DEMAND_taint_gpu]
      vBase[vLLM_baseline_Rollout]
    end
    subgraph gpuBurst [gpu_burst_SPOT_taint_gpu_NTH]
      vBurst[vLLM_burst_Rollout]
      so[KEDA_ScaledObject_Ohio]
    end
    nlb[Internal_NLB_dereg_30s]
    zA[vllm_svc_az_a]
    zB[vllm_svc_az_b]
    vBase --> zA
    vBase --> zB
    vBurst --> nlb
    so --> vBurst
    kedaOp --> so
    prom --> so
  end
  gw -->|peering_TLS_zonal_retry| zA
  gw --> zB
  gw -.->|dev| mock
```

## Request path and Spot drain

```mermaid
sequenceDiagram
  participant Client
  participant Gateway as LLM_Gateway_Mexico
  participant Cache as Valkey_RBAC_key
  participant Frontier as Frontier_APIs
  participant NLB as Ohio_Internal_NLB
  participant VLLM as vLLM_pod_Ohio
  Client->>Gateway: SSE_agent_stream
  Gateway->>Gateway: PAN_redact_rate_limit
  Gateway->>Cache: lookup_acl_fingerprint
  alt cache_hit_same_ACL
    Cache-->>Gateway: cached_response
  else cache_miss
    Gateway->>NLB: inference_redacted_payload
    NLB->>VLLM: TLS_8000
    VLLM-->>Gateway: token_stream
    Gateway->>Cache: store_with_ACL_key
  end
  Gateway-->>Client: SSE_chunks
  Note over VLLM: Spot_NTH_drain_shutdown_timeout_75s
  Note over Gateway: On_SLM_fail_retry_other_zonal_Service_SSE_open
  alt complex_or_SLM_saturation_or_429_5xx
    Gateway->>Frontier: frontier_fallback
  end
```

## Infra gaps vs Diagram A / Terraform

| Gap | Status |
|-----|--------|
| EKS managed node groups + GPU taints in Terraform | **Closed in [006](../infra/PLANS/006-InfraEksNodePoolsAndIdentity.md)** — use module outputs `node_pool_labels`, `gpu_taint` |
| vLLM Pod Identity for S3 weight pull | **Closed in 006** — SA `vllm` / ns `inference`; output `vllm_pod_identity_role_arn`; init container in 005 |
| NLB not in Diagram A | **K8s (005)** — internal `Service` / LBC on ELB-tagged Ohio GPU subnets; see [Diagram A](Diagram%20A-Infra.md) footnote |

See [k8s/PLANS/005-K8sGpuGateway.md](../k8s/PLANS/005-K8sGpuGateway.md).