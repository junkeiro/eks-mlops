# FinOps cost breakdown

Platform monthly estimate for **production-shaped** dev + stg + prd accounts (separate AWS accounts per Part 1). Target band: **$10,000–$12,000/mo** (case study). Prior **Ohio-only** appendix withdrew the incorrect **$2,352** pair line (2 × `g6.xlarge` on-demand = **$1,175**, not $2,352) and the **$2,600–$2,700** slice-as-platform subtotal.

## Assumptions

| Assumption | Value |
|------------|--------|
| Month | **730 hours** |
| LLM calls | **2,000,000 / month** (~450k agent flows × ~4.5 steps) |
| SLM offload | **75%** of calls on self-hosted 8B FP8 (~800 / ~150 tokens) |
| Frontier remainder | **25%** of calls still on frontier APIs |
| Frontier $ (booked) | **25% × $31,000** = **$7,750/mo** — uniform **$/call** share of today's spend (**not** re-tokenized by 3,500/350 vs 800/150 mix) |
| Semantic cache (booked headline) | **0%** full-hit on frontier remainder |
| Scenario row | **10%** full-hit on frontier line only → **−$775** |
| Dev/stg uptime factor | **0.5** — Mon–Sat 08:00–22:00 `America/Mexico_City` on dev+stg **Mexico CPU, NAT**, stg **`g6.xlarge`**, stg Ohio **`gpu-system`** |
| Network Firewall | **Production only** (3 AZ × $288.35); **no** endpoints in dev/stg — matches Terraform [`egress.tf`](../infra/terraform/modules/platform/egress.tf) (`environment == "prd"`). Dev/stg gateway/agents egress: **NAT** direct ([`inspected_to_nat`](../infra/terraform/modules/platform/routes.tf)). Non-prod: **no CDE / PAN**; weaker prompt-injection egress filter. |
| Prod GPU / EKS control planes | **24×7** |
| Mexico hourly rates | **us-east-1 list proxy** (`mx-central-1` not in cited price mirrors below) |
| GPU rates | **us-east-2** |
| CI runners | GitHub-hosted + one CodeBuild project — inside observability/endpoints noise ([`cicd/plans/005-CicdGitOpsLlmops.md`](../cicd/plans/005-CicdGitOpsLlmops.md)) |

## Unit rates (Linux on-demand unless noted)

| Resource | Rate | Monthly @ 730h | Sources |
|----------|------|----------------|---------|
| `g6.xlarge` (L4) | $0.8048/hr | $587.50 | [DoiT us-east-2](https://www.doit.com/compute/compute/aws/us-east-2/g6.xlarge), [Usage.ai](https://instances.usage.ai/aws/ec2/g6.xlarge), [InstanceFinder](https://instancefinder.com/aws/i/g6.xlarge.html) |
| `g5.xlarge` (A10G, rejected) | $1.006/hr | — | [DoiT us-east-2](https://www.doit.com/compute/compute/aws/us-east-2/g5.xlarge) |
| `g6e.xlarge` (L40S, rejected) | $1.861/hr | — | [InstanceFinder g6e](https://instancefinder.com/aws/i/g6e.xlarge.html) |
| `m6i.large` | $0.096/hr | $70.08 | [DoiT](https://www.doit.com/compute/compute/aws/us-east-1/m6i.large), [Usage.ai m6i.xlarge family](https://instances.usage.ai/aws/ec2/m6i.xlarge) |
| `m6i.xlarge` | $0.192/hr | $140.16 | same |
| Spot `g6.xlarge` (planning) | ~70% OD ≈ $0.563/hr | campaign fraction below | Spot varies; steady bill uses **2 campaign months × 1 node-mo / 12** |
| EKS control plane | $0.10/hr | $73.00/cluster | [Amazon EKS pricing](https://aws.amazon.com/eks/pricing/) |
| NAT Gateway | $0.045/hr | $32.85/AZ | [Amazon VPC pricing](https://aws.amazon.com/vpc/pricing/) (Ohio example); **public IPv4 on NAT excluded** |
| Network Firewall endpoint | $0.395/hr | $288.35/AZ | [AWS Network Firewall pricing](https://aws.amazon.com/network-firewall/pricing/); **processed GB ($0.065) not metered** |
| RDS PostgreSQL `db.t4g.medium` Single-AZ | $0.065/hr | $47.45 | [CloudCostDB](https://cloudcostdb.com/aws/databases/instances/db.t4g.medium/), [Aunomay](https://instances.aunomay.com/aws/rds/db.t4g.medium) |
| RDS PostgreSQL Multi-AZ | $0.129/hr | $94.17 | same mirrors |
| gp3 storage Multi-AZ | $0.23/GB-mo | thin — [Kompair](https://kompair.dev/offerings/aws-rds-postgres) only |

Counts from Terraform: dev `az_count=2`, no GPU; stg `az_count=2`, `gpu_az_count=1`; prd `az_count=3`, `gpu_az_count=2`; Mexico CPU mins per [`locals.tf`](../infra/terraform/modules/platform/locals.tf); GPU groups per [`eks_node_groups_gpu.tf`](../infra/terraform/modules/platform/eks_node_groups_gpu.tf). **Five** EKS clusters (dev/stg/prd Mexico + stg/prd Ohio GPU).

## Monthly line items (USD)

| Category | Build-up | USD/mo |
|----------|----------|--------|
| **GPU — prd baselines** | 2 × $587.50 ON_DEMAND 24×7 | 1,175.00 |
| **GPU — stg baseline** | 1 × $587.50 × 0.5 off-hours | 293.75 |
| **GPU — prd Spot burst** | $0.563 × 730 × (2/12) node-months (rounded) | 69.00 |
| **Ohio gpu-system** | prd $70.08 + stg $70.08 × 0.5 | 105.12 |
| **EKS control planes** | 5 × $73.00 | 365.00 |
| **Network Firewall — prd only** | 3 AZ × $288.35 | 865.05 |
| **NAT — prd** | 3 × $32.85 | 98.55 |
| **NAT — dev+stg** | 4 × $32.85 × 0.5 | 65.70 |
| **Mexico CPU — prd** | 2×$70.08 + 2×$140.16 | 420.48 |
| **Mexico CPU — dev+stg** | same stack × 0.5 | 280.32 |
| **Endpoints, peering, S3, ECR** | Part 1 allowance | 100.00 |
| **Observability** | CloudWatch OTLP + in-cluster Prometheus (nodes priced above) | 150.00 |
| **Data** | 1× RDS PostgreSQL + pgvector: prd Multi-AZ $94.17 + 100 GB×$0.23; stg+dev Single-AZ × 0.5; $25 backups — **4 GiB Phase 1 bet** | 190.00 |
| **Frontier API remainder** | 25% × $31,000 | 7,750.00 |
| **Booked total** | sum | **11,927.97** |
| **Scenario: 10% cache on frontier line** | −$775.00 | **11,152.97** (~**$11,153**) |

## Cost per 1,000 calls

| Scenario | Platform $/mo | $/1,000 calls |
|----------|---------------|---------------|
| **Today (100% frontier)** | $31,000 | **$15.50** |
| **Booked (0% cache)** | $11,927.97 | **$5.96** |
| **10% frontier full-hit** | $11,152.97 | **$5.58** |

**Reduction vs $31k (booked):** ≈ **61.5%** — within the **$10,000–$12,000/mo** target (**~$72** headroom to $12k).

## Ohio slice (corrected)

| Item | USD/mo |
|------|--------|
| 2× prd `g6.xlarge` on-demand | 1,175.00 |
| 1× stg `g6.xlarge` × 0.5 | 293.75 |
| Spot burst (campaign fraction) | 69.00 |
| Ohio `gpu-system` | 105.12 |
| **Ohio subtotal (GPU + gpu-system)** | **~1,642** |

Ohio is **~14%** of the booked platform total; frontier APIs remain the largest line (**~65%**).

## FinOps gate

Design validation: [finOps/DesignValidation.md](../finOps/DesignValidation.md) — Rounds 2–3 **APPROVED** ([`007-FinOpsAdr.md`](../finOps/PLANS/007-FinOpsAdr.md), [`008-FinOpsNonprodFirewall.md`](../finOps/PLANS/008-FinOpsNonprodFirewall.md)).