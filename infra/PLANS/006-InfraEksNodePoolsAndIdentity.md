# 006 Infra EKS node pools and vLLM identity

Grok 4.7 writes [infra/PLANS/006-InfraEksNodePoolsAndIdentity.md](infra/PLANS/006-InfraEksNodePoolsAndIdentity.md) (markdown body only). **Composer 2.5 (infra)** executes it. Do **not** implement [k8s/PLANS/005-K8sGpuGateway.md](k8s/PLANS/005-K8sGpuGateway.md) Kustomize in this pass except **contract updates** listed below.

## Gap ownership (Diagram B lines 78–84)

| Gap | Owner | Why |
|-----|--------|-----|
| No EKS managed node groups or GPU taints in Terraform | **Infra (006)** | `aws_eks_node_group`, capacity/labels/taints, instance types, Spot vs ON_DEMAND must match [001](infra/PLANS/001-InfraSetUp.md) GPU table and [005](k8s/PLANS/005-K8sGpuGateway.md) scheduling |
| No vLLM Pod Identity for S3 weight pull | **Infra (006)** IAM + `aws_eks_pod_identity_association` on Ohio cluster; scope **read-only** on Ohio model-artifacts bucket (+ `kms:Decrypt` on platform CMK). **K8s (005)** wires `ServiceAccount` + init container to the **fixed SA name** from outputs |
| NLB not in Diagram A | **K8s (005)** Internal `Service` / AWS LBC creates NLB ([005](k8s/PLANS/005-K8sGpuGateway.md) already). **Infra (006)** only **prerequisites**: internal ELB subnet tags on Ohio `gpu_*` subnets; optional note on [Diagram A](DELIVERABLES/Diagram%20A-Infra.md) that NLB is provisioned by Kubernetes, not Terraform |

```mermaid
flowchart LR
  subgraph infra006 [Infra_006]
    ng[node_groups_taints]
    pi[vLLM_Pod_Identity]
    tags[ELB_subnet_tags]
  end
  subgraph k8s005 [K8s_005]
    manifests[Rollouts_Services]
    nlb[Internal_NLB_Service]
    init[S3_init_container]
  end
  ng --> manifests
  pi --> init
  tags --> nlb
```

## Design to implement in Terraform

Extend [infra/terraform/modules/platform/](infra/terraform/modules/platform/):

**New files (or split):** `eks_node_groups_mexico.tf`, `eks_node_groups_gpu.tf`, extend `iam.tf`, `outputs.tf`.

**Mexico cluster** (`platino-<env>-mx`):

- `cpu-system` — ON_DEMAND, `agents` subnets, multi-AZ; labels `platino.io/node-pool=cpu-system`; taint none; for addons / system (future LBC on CPU if needed).
- `cpu-apps` — ON_DEMAND, same subnets; labels `platino.io/node-pool=cpu-apps`; min sizes per env (gateway spread: prd min ≥2 nodes across AZs).

**Dev:** only Mexico groups; **no** Ohio resources (`enable_gpu=false` unchanged).

**Ohio cluster** (`platino-<env>-mx-gpu`):

- `gpu-system` — ON_DEMAND, small (e.g. `t3.medium` or `m6i.large`); label `platino.io/node-pool=gpu-system`; **no GPU taint** (KEDA/Prometheus).
- `gpu-baseline-a` / `gpu-baseline-b` (prd) or single `gpu-baseline` (stg) — align with [001 GPU table](infra/PLANS/001-InfraSetUp.md): ON_DEMAND `g6.xlarge`, `min=max=1` per group, subnet pin per AZ where specified.
- `gpu-burst` — SPOT `g6.xlarge`, `min=0`, `max=2`, labels for burst pool.
- **Taint** on baseline + burst groups: `nvidia.com/gpu=true:NoSchedule` (EKS node group `taint` block).
- **Labels:** `platino.io/node-pool`, `platino.io/capacity-type`, `platino.io/zone` (for zonal Services in 005).

**IAM / Pod Identity:**

- New role `vllm-inference` — `s3:GetObject`, `s3:ListBucket` on `aws_s3_bucket.model_artifacts_gpu[0]` (and prefix), `kms:Decrypt` on platform CMK; **no** Secrets Manager.
- `aws_eks_pod_identity_association` on **GPU** cluster: namespace `inference`, service account **`vllm`** (document as contract for 005).

**GPU workers:** attach `AmazonEKSWorkerNodePolicy`, `AmazonEKS_CNI_Policy`, `AmazonEC2ContainerRegistryReadOnly` (+ SSM if using GPU AMI bootstrap). Use EKS-optimized AMI with GPU or `AL2023_x86_64_NVIDIA` per AWS doc reference in plan (no `terraform apply` in this plan unless José asks).

**Outputs** (for 005):

- `vllm_pod_identity_role_arn`
- Node pool label keys/values (or JSON map)
- Ohio cluster name / region (already partially present)

**Subnet tags (Ohio `gpu` subnets):** `kubernetes.io/role/internal-elb = 1` for internal NLB.

## Design gate (light)

One `grok-4.7-high-fast` reviewer, **local files only** (same invocation pattern as [004](infra/PLANS/004-DesignGateFastReviewer.md)).

**Read:** `AGENTS.md`, non-negotiable rules, 001, 006 plan body, [005](k8s/PLANS/005-K8sGpuGateway.md) node-pool section, [Diagram B](DELIVERABLES/Diagram%20B-Kubernetes.md) gap table, amended module snippets.

**Append:** `## Round 4 — EKS node pools (grok-4.7-high-fast)` to [infra/DesignValidation.md](infra/DesignValidation.md).

**If REJECTED:** HANDOFF + stop. **If APPROVED:** implement Terraform, `terraform fmt` + `validate` all envs, update docs.

## Documentation updates (post-validate)

- [DELIVERABLES/Diagram B-Kubernetes.md](DELIVERABLES/Diagram%20B-Kubernetes.md) — replace gap table rows 1–2 with “**closed in 006**” + link; row 3 unchanged (K8s NLB).
- [DELIVERABLES/Diagram A-Infra.md](DELIVERABLES/Diagram%20A-Infra.md) — one-line footnote: internal NLB is Kubernetes-provisioned on Ohio GPU subnets (tagged).
- [AGENT_FILES/MEMORY.md](AGENT_FILES/MEMORY.md) — node pool names + vLLM SA contract.
- [AGENT_FILES/HANDOFF.md](AGENT_FILES/HANDOFF.md) — tell **005 executor** to use outputs/SA name before merging Ohio manifests.

## Coordination with 005 (Kubernetes agent)

After 006 **APPROVED** + validate:

| 005 change | Trigger |
|------------|---------|
| `serviceAccountName: vllm` in Ohio base | Pod Identity association |
| `nodeSelector` / `tolerations` / spread | Node labels & GPU taint from 006 |
| Remove “deferred IAM” from Architecture Part 2 | Identity live in Terraform |

005 may proceed **in parallel** on Mexico manifests; **Ohio vLLM apply-order** should assume 006 lands first.

## Out of scope

- AWS Load Balancer Controller Helm/manifest (005)
- `terraform apply`, full GPU AMI user-data (NVIDIA daemonset is 005)
- New FinOps table (Part 5)
- Commits unless José asks

## Plan file

Create [infra/PLANS/006-InfraEksNodePoolsAndIdentity.md](infra/PLANS/006-InfraEksNodePoolsAndIdentity.md) with this content when executing (Grok session writes file; this Cursor plan is the approval artifact).
