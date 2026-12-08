# 005 — Kubernetes, GPU Serving (vLLM), LLM Gateway (Part 2)

## Scope

Composer executes this plan after Grok wrote it. Do **not** change [infra/terraform/](../../infra/terraform/) in this part unless a design-gate REJECT lists Terraform as blocking (it should not). No commits unless José asks.

**Locked inputs:** [001-InfraSetUp.md](../../infra/PLANS/001-InfraSetUp.md), [MEMORY.md](../../AGENT_FILES/MEMORY.md), [.cursor/rules/non-negotiable-platform.mdc](../../.cursor/rules/non-negotiable-platform.mdc).

| Cluster | Region | Name pattern | Workloads |
|---------|--------|--------------|-----------|
| CPU | `mx-central-1` | `platino-<env>-mx` | LLM Gateway, LangGraph, Valkey, KEDA operator (metrics consumer) |
| GPU | `us-east-2` | `platino-<env>-mx-gpu` | vLLM only (stg/prd) |

Dev: CPU cluster only; CPU mock for vLLM in namespace `inference`.

---

## Deliverables (this plan)

1. Part 2 sections in [DELIVERABLES/Architecture Document.md](../../DELIVERABLES/Architecture%20Document.md).
2. [DELIVERABLES/Diagram B-Kubernetes.md](../../DELIVERABLES/Diagram%20B-Kubernetes.md).
3. Design gate → [k8s/DesignValidation.md](../DesignValidation.md) (`grok-4.7-high-fast`, local files only).
4. If APPROVED: [k8s/](../) Kustomize (ohio + mexico) + [DELIVERABLES/k8s/vllm-rollout.yaml](../../DELIVERABLES/k8s/vllm-rollout.yaml) (≤100 lines).
5. Static validation: `kubectl kustomize`, `kubectl apply --dry-run=client`, `kubeconform`.
6. Update MEMORY, HANDOFF, TASKS Part 2.

---

## Rubric mapping (case study Part 2)

### Node pools & scheduling

- **Mexico:** `cpu-system` (addons only), `cpu-apps` (gateway spread across AZs, LangGraph, Valkey 3×). On-demand, multi-AZ.
- **Ohio:** `gpu-system` (KEDA + Prometheus scraper), `gpu-baseline` ON_DEMAND (1/AZ prd), `gpu-burst` SPOT (`min=0`, `max=2`) with **aws-node-termination-handler**.
- Taint `nvidia.com/gpu=true:NoSchedule`; vLLM toleration + `nvidia.com/gpu: 1`. Baseline pods labeled `platino.io/zone` for zonal Services.
- `topologySpreadConstraints` on baseline (prd: 2 replicas / 2 AZ). PDB: prd `minAvailable: 1`; stg omits PDB or `maxUnavailable: 1` for rolls.

### Spot resilience & fast cold starts

- Client SSE terminates only at Mexico gateway.
- Spot burst: **NTH** cordon/drain on 2 min notice; pod grace 90s, preStop 15s, `--shutdown-timeout 75`.
- NLB: internal scheme annotation + target deregistration 30s; **TLS at NLB (ACM)**; vLLM HTTP behind NLB.
- Gateway retries on peer **zonal Service** hostname from ConfigMap.
- Weights: init container + Pod Identity S3 pull to NVMe `hostPath` — **closed in infra 006**.

### Smart autoscaling

- **KEDA on Ohio** `gpu-system`; `ScaledObject` scales burst Rollout only.
- PromQL sums waiting/KV metrics on **baseline** vLLM pods (always emitting); thresholds 5 / 0.8.
- Burst: `minReplicaCount: 0`, `maxReplicaCount: 2`. Campaign pre-scale `desired=2` only (max unchanged).

### Capacity math

Assume **75%** of LLM calls → SLM (800 in / 150 out). Planning **2.0 SLM req/s per L4** (benchmark ~2.04 req/s at c=10, FP8/L4 — [llm-inference-bench](https://github.com/amitgambhir/llm-inference-bench)). Case-study **P95 &lt; 400 ms** = **TTFT**, not end-to-end generation.

| Profile | LLM req/s | SLM req/s (×0.75) | On-demand GPUs | Spot GPUs | Notes |
|---------|-----------|-------------------|----------------|-----------|-------|
| Normal | 1.2 | 0.9 | 2 | 0 | 1 per Ohio AZ |
| Sustained peak | 6 | 4.5 | 2 | ≥1 warm (max 2) | needs burst in campaigns |
| Burst 90s | 15–20 | 11–15 | 2 | 2 (warm) | ~8 SLM req/s; overflow → frontier; no cold-start chase |

### Gateway resilience

- Namespace `llm-gateway`, ≥2 replicas, PDB, Pod Identity (Terraform association gateway SA).
- Pipeline: PAN/PCI redact → rate limit → RBAC-aware cache → route.
- Cache key: `model + prompt_hash + tool_schema_ver + acl_fingerprint` (sorted doc IDs allowed).
- Valkey on `cpu-apps` (private).
- Providers: two frontier + Ohio internal NLB (TLS 8000).
- Circuit breaker on 429/5xx; vLLM SA **no** Secrets Manager read.

---

## Diagram B

Two Mermaid diagrams in deliverable file: (1) clusters/pools, (2) request path + Spot drain note.

**Infra (006):** node groups, GPU taints, vLLM Pod Identity — closed in [006](../../infra/PLANS/006-InfraEksNodePoolsAndIdentity.md); use Terraform outputs. **Still K8s:** NLB Service, LBC, init container, manifests. See [006-K8sInfraContract.md](006-K8sInfraContract.md).

---

## Design gate

**Reviewer invocation:** `Task` / `generalPurpose`, `model: grok-4.7-high-fast`. **Read only:** `AGENTS.md`, `.cursor/rules/non-negotiable-platform.mdc`, this file, Architecture Part 2, Diagram B, Diagram A, `infra/terraform/modules/platform/eks.tf`, `gpu_eks.tf`. **Forbidden:** WebFetch, WebSearch, browser. **Write:** append `k8s/DesignValidation.md` only.

**Follow-on:** [006-K8sInfraContract.md](006-K8sInfraContract.md) aligns manifests with infra 006 outputs.

## Out of scope

Terraform node groups, apply to live clusters, Part 3 CI content, FinOps Part 5.