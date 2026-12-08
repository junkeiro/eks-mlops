# 002 Infra design remediation

Grok 4.7 writes this plan. Composer 2.5 executes it. Do **not** edit `.cursor/plans/part_1_infra_setup_f3dcefdf.plan.md`. Do **not** run `terraform apply` in this pass.

**Goal:** Make [001-InfraSetUp.md](001-InfraSetUp.md) the single reviewed source again, with design text and Mermaid diagrams that answer both `Verdict: REJECTED` blocks in [DesignValidation.md](../DesignValidation.md). After amendment, run a **second** design gate; only if both round-2 reviewers `APPROVED`, resume [001](001-InfraSetUp.md) execution steps 6–11 (Terraform, deliverables, validate).

## Rejection → design fix matrix

| Theme | Reviewer concern | Amended design (must appear in 001 + diagrams) |
| --- | --- | --- |
| 99.9% / GPU | Spot-only prd GPU + weight reload burns downtime budget | **Prd Ohio:** two node groups — `gpu_baseline` **ON_DEMAND** `min=1` `max=2` `g6.xlarge`; `gpu_burst` **SPOT** `min=0` `max=2`. **Stg:** one **ON_DEMAND** `g6.xlarge` (no Spot-only). Dev: no GPU VPC. Document that pre-warmed weights come from Ohio S3 replica (below) to cap reload time. |
| Multi-AZ Mexico | One subnet per tier in diagrams vs 2–3 AZs | Subnets are **per AZ**: `public`, `firewall`, `gateway`, `agents`, `data`, `endpoints` (and `rotation` — see secrets). EKS control plane and future node groups span every selected AZ. Diagrams use `AzA` / `AzB` / (`AzC` prd only) repetition, not a single logical subnet. |
| Firewall / NAT HA | One firewall endpoint; one NAT path per prd | **Per AZ:** Network Firewall endpoint in `firewall_<az>`; that subnet’s route table default route → **NAT in the same AZ** (`public_<az>`). Gateway `<az>` default route → firewall endpoint in **same AZ**. No shared firewall route table across AZs. |
| Gateway AZ loss | Gateway is only tier that peers to Ohio | **Every** `gateway_<az>` subnet may route to Ohio GPU CIDR (same peering connection). Frontier egress stays per-AZ via local firewall→NAT. Loss of one AZ leaves other gateway subnets + GPU paths (prd still has ≥1 on-demand GPU in surviving AZ). |
| GPU vs firewall | Peering bypasses Network Firewall | **By design:** east–west inference is **not** frontier egress; it does not use NAT/IGW. Document **TLS 1.2+ on TCP 8000** (vLLM) on the peering path; **no cleartext PAN** (strip at gateway — Part 2 app; Part 1 network + doc). Frontier traffic still **gateway → firewall → NAT only**. Diagram 2 must show **two paths**: `PathFrontier` (firewall) vs `PathInference` (peering, TLS 8000). |
| GPU security group | Whole gateway CIDR includes Lambda | Move rotation Lambda to dedicated **`rotation_<az>`** subnets (Mexico only): **no** route to Ohio peering. GPU SG ingress **TCP 8000** from **gateway subnet CIDRs only** (not rotation, not agents/data). |
| PCI / PAN / CDE | Ohio connected before strip control | Keep Suggestion 1 (PAN does not travel). Add **Assumption line** in 001: Ohio GPU VPC is **out of CDE** because only redacted inference payloads cross peering; QSA maps CDE to Mexico data/gateway path that can see PAN. **Part 1** does not enable production inference traffic flags in CI until Part 2 strip is merged (document as promotion gate, not Terraform hack). |
| Secrets policy | Gateway-only `GetSecretValue` vs rotation Lambda | **Two IAM principals:** (1) LLM Gateway Pod Identity — `secretsmanager:GetSecretValue` only; (2) **rotation Lambda execution role** — `PutSecretValue`, `UpdateSecret`, `DescribeSecret` on that secret only. **No** resource policy that blocks the rotation role. Frontier API key = **separate secret** (Part 3 rotation); Part 1 secret is platform-internal credential only. `enable_secret_rotation` false in dev; true stg/prd. |
| SM VPC endpoint | SG allows whole VPC | Interface endpoint SG: **443 from `gateway_<az>` + `rotation_<az>` CIDRs only** for `secretsmanager`; other endpoints scoped to tiers that need them (agents/gateway for ECR, etc.), not `0.0.0.0/0` via whole-VPC CIDR. |
| Flow logs 30d | PCI 10.5.1 twelve-month trail | **Prd Mexico + Ohio:** VPC flow logs → **S3** in `mx-central-1` (bucket per account/env), lifecycle **≥365 days**. Dev/stg: REJECT-only, 30-day CloudWatch acceptable. |
| Ohio artifacts | No image/weight path without NAT | **Part 1 Terraform modules:** (1) S3 bucket Mexico for model artifacts + **CRR** to Ohio GPU access bucket (encrypted, same account). (2) **ECR replication** `mx-central-1` → `us-east-2` for `vllm/*` repo (or registry prefix). GPU nodes pull only via **private** Ohio ECR + S3 endpoints. No IGW/NAT in Ohio GPU VPC. |
| State region | Backend could be outside Mexico | **Contract:** remote state bucket **must** be in `mx-central-1` per account; `backend.tf` comment + env variable validation `backend_region == "mx-central-1"`. |
| CI credentials | Long-lived keys on provisioner role | **Contract:** CI uses **GitHub OIDC** → `sts:AssumeRoleWithWebIdentity` on provisioner role; no static AWS keys in repo or MEMORY. Providers still `assume_role` that OIDC-fed role. |
| Diagram 1 | Missing stg peering arrow | Draw **`stgMx --> stgGpu`** peering edge same as prd. |
| Diagram 2/3 consistency | Missing S3/DDB/SSM endpoints; vLLM port vs 443; GPU one subnet | Align endpoint lists; label **8000/TLS** inference; gateway endpoints shown as **route table associations** (note on diagram); Ohio GPU **per-AZ** node groups in prd. |

## What to change in [001-InfraSetUp.md](001-InfraSetUp.md)

Composer 2.5 applies these edits **in place** (same file, no new plan number for execution):

1. Add a short **Amendment** subsection after the title: amended per `002-InfraDesignRemediation.md` and [DesignValidation.md](../DesignValidation.md) round 1.
2. Replace **GPU placement** Ohio bullet (Spot-only counts) with the **node group table** above; update FinOps bullet (~+$588/mo prd on-demand baseline; revise Ohio total estimate).
3. Replace **AZ layout**, **Ohio GPU cluster**, **Identity and encryption**, **flow logs**, **backend/CI** paragraphs with amended text from the matrix.
4. Replace all **three Mermaid diagrams** with versions that implement per-AZ tiers, dual egress paths, stg peering, rotation subnets, Ohio per-AZ GPU, and explicit **8000/TLS** inference labels.
5. Add Terraform module files to the tree in execution step 6: `artifact_replication.tf`, `ecr_replication.tf`, `flow_logs_s3.tf` (or fold into existing files if smaller).
6. Update **Official sources** list (step 7): add bullets for ECR replication and S3 CRR (AWS docs URLs); update Ohio cost bullet for on-demand baseline.
7. Extend **Suggestion 1** with: prd keeps **at least one on-demand** GPU node for 99.9% when frontier is down (Spot for burst only).
8. Remove obsolete **Suggestions** bullet that deferred on-demand GPU to Part 2 (now in design).
9. In **execution order step 4**, change re-gate instructions (see below).

Do **not** change steps 1–3 scaffold outcomes (directories already exist).

## Second design gate (re-validation)

Before Terraform:

1. In [DesignValidation.md](../DesignValidation.md), rename existing content to `## Round 1 — superseded` (keep text for audit).
2. Run two sequential **`grok-4.7-high`** subagents. Each reads [AGENTS.md](../../AGENTS.md), [.cursor/rules/non-negotiable-platform.mdc](../../.cursor/rules/non-negotiable-platform.mdc), **amended** [001-InfraSetUp.md](001-InfraSetUp.md), and round 1 (to confirm fixes).
3. Each appends under `## Round 2 — Reviewer 1 (grok-4.7-high)` / `## Round 2 — Reviewer 2 (grok-4.7-high)` with criticism only, ending `Verdict: APPROVED` or `Verdict: REJECTED`.
4. If either round-2 verdict is not `APPROVED`: update [AGENT_FILES/HANDOFF.md](AGENT_FILES/HANDOFF.md) and **stop** (no Terraform).
5. If both `APPROVED`: continue **001** steps 6–11 unchanged (Diagram A, arch sources, Terraform, MEMORY, fmt/validate, FinOps appendix, HANDOFF, Part 1 checkbox only after validate).

**Reviewer checklist** (embed at end of 001 execution step 4 so subagents verify explicitly):

- No GPU in `mx-central-1`; peering only VPC; stg + prd peering on Diagram 1.
- Prd ≥1 on-demand GPU; not Spot-only.
- Per-AZ firewall + NAT + gateway; not single-AZ diagrams.
- Rotation subnets separated; GPU SG sources gateway subnets only; port **8000** + TLS documented.
- Secrets: gateway read vs rotation write roles; frontier key separate.
- Ohio artifact path via S3 CRR + ECR replication; no Ohio NAT.
- Prd flow logs ≥365d to S3; state bucket region `mx-central-1`; CI OIDC only.

## Diagram 1 sketch (for 001 body)

```mermaid
flowchart TB
  subgraph stgAccount [StgAccount]
    stgMx[MexicoVpc]
    stgGpu[GpuVpc_Ohio]
    stgMx -->|VPC_peering| stgGpu
  end
  subgraph prdAccount [PrdAccount]
    prdMx[MexicoVpc]
    prdGpu[GpuVpc_Ohio]
    prdMx -->|VPC_peering| prdGpu
  end
```

(Keep dev without GPU; include state buckets and env roots as in current 001.)

## Diagram 3 structural rule

For each Mexico AZ block, list: `public`, `firewall`, `gateway`, `rotation`, `agents`, `data`, `endpoints` with member resources. Separate **Ohio** `gpu_<az>` + `endpoints_<az>`. Annotate gateway endpoints as **associated to route tables**, not “inside” a single shared subnet box.

## FinOps note (for step 11 after approval)

Update Ohio line: **1 on-demand prd + 1 on-demand stg + up to 2 Spot prd burst**; recalculate monthly (~$1,420 → ~$2,000–$2,100 Ohio slice — still a fraction of $10k–$12k; full table remains Part 5).

## Files touched by this plan

| File | Action |
| --- | --- |
| [002-InfraDesignRemediation.md](002-InfraDesignRemediation.md) | Create (this plan body, markdown only) |
| [001-InfraSetUp.md](001-InfraSetUp.md) | Amend design, diagrams, execution step 4, FinOps/sources |
| [DesignValidation.md](../DesignValidation.md) | Archive round 1; append round 2 reviews |
| [AGENT_FILES/HANDOFF.md](AGENT_FILES/HANDOFF.md) | After re-gate pass/fail |
| [AGENT_FILES/MEMORY.md](../../AGENT_FILES/MEMORY.md) | Only after round-2 APPROVED + Terraform validate (via 001 step 8) |

## Out of scope for 002

Implementing Terraform, filling Diagram A deliverable, full architecture document, Part 2 gateway strip code, frontier secret rotation, and editing the Cursor-internal plan file.
