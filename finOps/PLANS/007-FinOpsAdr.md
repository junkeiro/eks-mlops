# 007 — FinOps & Architecture Decision Record (Part 5)

## Scope

Composer executes this plan after Grok wrote it. No Terraform, Kubernetes, CI, or commit unless José asks.

**Locked inputs:** [005-K8sGpuGateway.md](../../AGENT_FILES/PLANS/005-K8sGpuGateway.md), [006-InfraEksNodePoolsAndIdentity.md](../../infra/PLANS/006-InfraEksNodePoolsAndIdentity.md), [006-SreObservabilityDr.md](../../sre/PLANS/006-SreObservabilityDr.md), [MEMORY.md](../../AGENT_FILES/MEMORY.md), [.cursor/rules/non-negotiable-platform.mdc](../../.cursor/rules/non-negotiable-platform.mdc).

---

## Deliverables (this plan)

1. Part 5 sections in [DELIVERABLES/Architecture Document.md](../../DELIVERABLES/Architecture%20Document.md); retitle H1 **Parts 1–4, 5**; **keep Part 3** (Round 2 APPROVED per [cicd/DesignValidation.md](../../cicd/DesignValidation.md)); do **not** edit Part 2 infra-gap (already current post-006).
2. Replace [DELIVERABLES/FinOpsCostBreakdownTable.md](../../DELIVERABLES/FinOpsCostBreakdownTable.md) with full platform table.
3. Design gate → [finOps/DesignValidation.md](../DesignValidation.md) (`grok-4.7-high-fast`, local files only).
4. If APPROVED: deliverables above; update MEMORY, HANDOFF, TASKS Part 5 + FinOps checklist.

---

## Rubric mapping (case study Part 5)

### GPU & compute optimization

| Topic | Decision |
|-------|----------|
| Hardware | **`g6.xlarge`** (1× NVIDIA L4, 24 GB) in `us-east-2`. Reject **A10G** (`g5.xlarge` ~$1.006/hr) and **L40S** (`g6e.xlarge` ~$1.861/hr): baselines are **2× on-demand L4** (1/AZ), not larger SKUs; two L40S exceed GPU budget. |
| Quantization | **FP8** (~9 GB) — `--quantization fp8` on [`k8s/ohio/overlays/prd/vllm-baseline-a.yaml`](../../k8s/ohio/overlays/prd/vllm-baseline-a.yaml), `vllm-baseline-b.yaml`, [`stg/vllm-baseline-rollout.yaml`](../../k8s/ohio/overlays/stg/vllm-baseline-rollout.yaml); burst image `8b-fp8` on [`vllm-burst-rollout.yaml`](../../k8s/ohio/base/vllm-burst-rollout.yaml). **INT4** Phase 2 only after new golden-set eval. |
| Continuous batching | vLLM default; planning **~2.0 SLM req/s per L4** (005). Normal **0.9 SLM req/s** → two OD GPUs suffice. |
| Spot vs on-demand | **On-demand** `gpu_baseline_a/b` `min=max=1` 24×7 (HA floor). **Spot** only `gpu_burst` `min=0` `max=2` + NTH — **not** the 99.9% floor. |
| Off-hours dev/stg | Price dev/stg Mexico CPU, NAT, Network Firewall, stg `g6.xlarge`, stg Ohio `gpu-system` at **0.5** (Mon–Sat 08:00–22:00 `America/Mexico_City`). Dev has **no GPU VPC**. EKS control planes **24×7**. Gap: Terraform `desired_size` not scheduled — this pass does not add automation. |
| Cost-allocation tags | Existing: `Environment`, `Platform`, `CostCenter=ai-platform` ([`locals.tf`](../../infra/terraform/modules/platform/locals.tf)). Dictionary: **`BusinessUnit`** (`stores`, `ecommerce`, `credit`, `platform`); **`UseCase`** (`slm-inference`, `agent-gateway`, `data-pipeline`, `rag`, `observability`, `shared-network`). Ohio GPU → `platform` / `slm-inference` only; `credit` on Mexico gateway/data path. Terraform apply of new keys: follow-up. |

### ADR (one)

**Title:** Self-hosted Kubernetes vLLM *vs.* managed / low-cost frontier APIs.

| | |
|---|---|
| **Decision** | Self-host 8B FP8 on EKS for **~75%** simple calls (~800/150 tokens); frontier for complex steps, **429/5xx**, burst **>~8 SLM req/s**. |
| **Alt 1** | 100% frontier → ~$31k/mo status quo. |
| **Alt 2** | 100% self-host → 90s burst and quality bar exceed 5-person team without model training. |
| **Consequences** | ~**$1,175/mo** two warm L4s; ops burden; FP8 locked; Spot cannot be HA floor. |

Do **not** ADR gateway vs direct SDK (gateway-only secrets rule) or monorepo vs per-repo CI (Part 3 not approved).

### Phasing note (6–8 lines)

Phase **1 (first 90 days)** ships the locked GPU mix (2× prd on-demand L4, Spot burst only), FP8 weights, and vLLM continuous batching; dev/stg run on the Mon–Sat 08:00–22:00 **operating schedule** in the cost model while Terraform mins stay 24×7 until a scheduler lands. Enable the **BusinessUnit** / **UseCase** tag dictionary in CUR reports; keep in-cluster Prometheus plus CloudWatch traces (no AMP). Book **0%** semantic cache on frontier spend; skip Compute Savings Plans until one month of GPU utilization is measured. **Booked platform ~$12,504.67/mo** (~$505 above the $12k cap)—headline rounded **$12,505** in summary tables only.

Phase **2** records Valkey full-hit rate before booking it (~7% of the $7,750 frontier line closes the cap to ~$11,730). Then add Savings Plans on baselines, S3 Express weight sync, AMP/Grafana, larger RDS/pgvector if `db.t4g.medium` (4 GiB) is tight, and INT4 only after a new eval gate. Do not add a third always-on GPU or move the HA floor to Spot. Multi-region DR remains out of scope beyond a one-sentence note.

---

## Architecture document edits (post-approval)

- H1: **Architecture document (draft — Parts 1–4, 5)**.
- **Do not** rewrite Part 2 infra-gap or Part 3 (already in deliverable).
- Remove trailing **“Parts 3 and 5: pending”** if present; replace with nothing or **“Part 5 below.”**
- Add **Part 5 — Official sources**, **Part 5 — GPU and compute**, **Part 5 — ADR**, **Part 5 — Phasing** (concise prose from rubric above).

---

## FinOps cost table (post-approval)

**Assumptions:** Month = 730 h. **2,000,000** calls/mo. Frontier remainder = **25%** × case-study **$31,000** = **$7,750** (uniform $/call; **not** reweighted by 800/150 vs 3,500/350 token mix). Mexico list prices = **us-east-1 proxy** (`mx-central-1` not in cited sources). GPU = **us-east-2**. **Booked: 0% semantic cache.** Scenario: **10%** full-hit on frontier remainder only → **$11,730**.

**Correct Part 1 Ohio math:** 1× `g6.xlarge` ≈ **$587.50/mo** (@ $0.8048/hr); 2× = **$1,175** — not $2,352. Withdraw **$2,600–$2,700** slice as full-platform subtotal.

| Line | Rate / build-up | USD/mo |
|------|-----------------|--------|
| Prd GPU 2× `g6.xlarge` ON_DEMAND | $0.8048/hr × 730 × 2 | 1,175.00 |
| Stg GPU 1× `g6.xlarge` × 0.5 | $587.50 × 0.5 | 293.75 |
| Prd Spot burst | ~$0.563/hr × 730 × (2/12) node-mo campaign | 68.63 |
| Ohio `gpu-system` | prd $70.08 + stg $70.08×0.5 | 105.12 |
| EKS control planes | 5 × $0.10/hr × 730 | 365.00 |
| Network Firewall | prd 3×($0.395×730); dev+stg 4 AZ×0.5 | 865.05 + 576.70 |
| NAT Gateway | prd 3×$32.85; dev+stg 4×$32.85×0.5 | 98.55 + 65.70 |
| Mexico CPU | prd 2×$70.08+2×$140.16; dev+stg same×0.5 | 420.48 + 280.32 |
| Endpoints, peering, S3, ECR | allowance (Part 1) | 100.00 |
| Observability | CloudWatch + in-cluster Prom allowance | 150.00 |
| Data (single RDS PG + pgvector) | prd Multi-AZ $94.17 + 100 GB×$0.23; stg/dev Single-AZ×0.5; backup $25 | 190.17 |
| Frontier API remainder | 25% × $31,000 | 7,750.00 |
| **Booked total** | sum of lines | **12,504.67** |
| Scenario 10% full-hit on frontier line only | −$775 | **11,729.67** (~$11,730) |

**Cost per 1,000 calls:** booked **$6.25** (`12,504.67/2M×1000`); scenario **$5.86**; today **$15.50**. Reduction vs $31k ≈ **59.7%** (booked slightly above $10k–$12k band). Summary may round total to **$12,505** with footnote “exact **$12,504.67**”.

**CI:** GitHub-hosted + CodeBuild contract ([`cicd/plans/005-CicdGitOpsLlmops.md`](../../cicd/plans/005-CicdGitOpsLlmops.md)) — no separate runner fleet line; inside observability/endpoints noise.

**Unit rate citations:** see parent execution plan / FinOps table sources (g6, g5, g6e, Network Firewall, EKS, NAT, m6i, RDS).

---

## Design gate

**Reviewer:** `Task` / `generalPurpose`, `model: grok-4.7-high-fast`. **Read only:** `AGENTS.md`, `.cursor/rules/non-negotiable-platform.mdc`, `AGENT_FILES/MEMORY.md`, case study Part 5, this file, Architecture doc, FinOps draft, `infra/terraform/modules/platform/locals.tf`, `eks_node_groups_mexico.tf`, `eks_node_groups_gpu.tf`, `envs/*/main.tf`, `k8s/ohio/overlays/prd/vllm-baseline-a.yaml`, `k8s/ohio/base/vllm-burst-rollout.yaml`. **Forbidden:** WebFetch, WebSearch, browser. **Write:** append `finOps/DesignValidation.md` only.

Section: `## Round 1 — Reviewer (grok-4.7-high-fast)`. Final line: `Verdict: APPROVED` or `Verdict: REJECTED`.

Parent fallback per [004-DesignGateFastReviewer.md](../../infra/PLANS/004-DesignGateFastReviewer.md) if subagent stalls ~3 min.

**Reject if:** unmeasured cache as only total; doubled L4 GPU math; Spot as HA floor; dev GPU; ADR on gateway/CI; $12,505 sum mismatch.

**If REJECTED:** HANDOFF + stop (no deliverable edits).

**If APPROVED:** implement Architecture Part 5 + FinOps table; MEMORY, HANDOFF, TASKS.

---

## Execution order

1. Write this plan — done.
2. Design gate → `finOps/DesignValidation.md`.
3. On APPROVED: Architecture + FinOps deliverables.
4. MEMORY, HANDOFF, TASKS.