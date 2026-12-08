# 008 — Non-production Network Firewall cost (booked & Terraform)

## Scope

Composer executes after this plan. Amends **007** booked total to under **$12k** by omitting dev/stg firewall endpoints. **Production** keeps per-AZ Network Firewall.

**Baseline:** [007-FinOpsAdr.md](007-FinOpsAdr.md) booked **$12,504.67**; remove dev+stg line **$576.70** → **$11,927.97**.

| Metric | Value |
|--------|--------|
| Booked total | **$11,927.97** |
| $/1,000 calls | **$5.96** |
| 10% frontier full-hit | **$11,152.97** |
| Prd firewall | 3 × $288.35 = **$865.05** |

**Constraint:** Dev/stg **no CDE / PAN**; egress inspection weaker (NAT-only default). Case study egress rule applies fully in **prd**.

## Terraform

[egress.tf](../../infra/terraform/modules/platform/egress.tf): policy, rule group, `per_az` firewall — **prd only** (`count` 0 dev/stg).

[routes.tf](../../infra/terraform/modules/platform/routes.tf): `inspected_to_firewall` prd only; `inspected_to_nat` dev/stg on `inspected_egress` → `nat_gateway.per_az`.

Firewall **subnets** unchanged (no hourly charge without endpoint).

Post-edit: `terraform validate` (`init -backend=false`) on dev/stg/prd env roots. No `apply`.

## Docs

[FinOpsCostBreakdownTable.md](../../DELIVERABLES/FinOpsCostBreakdownTable.md), Architecture Part 1 + Part 5, MEMORY, HANDOFF, AIToolUsageNote.

## Design gate

**Reviewer:** `grok-4.7-high-fast`, local files only → append [finOps/DesignValidation.md](../DesignValidation.md) **Round 3**.

**Reject if:** prd firewall ≠ `az_count`; dev/stg route still needs firewall endpoint; math ≠ $11,927.97; PAN in dev/stg implied.

**If APPROVED:** Terraform + docs. **If REJECTED:** HANDOFF only.