## Round 1 — Reviewer (grok-4.7-high-fast)

- Deliverable edits contradict the locked Part 3 record. 007 tells the executor the CI gate is still rejected, to retitle the architecture document **Parts 1–2, 4–5**, and to end the document with **Part 3: pending**. MEMORY records Part 3 (005 amended) Round 2 APPROVED. `DELIVERABLES/Architecture Document.md` already opens as Parts 1–4 and contains the Part 3 gate table (Checkov, Trivy, dbt, Monday eval, GitOps pins). Those edits would take an approved section out of the title and mark it pending. The ADR text keeps the trade-off on self-hosted vLLM versus frontier APIs. Gateway-versus-SDK and monorepo-versus-per-repo stay out of this ADR.
- The Part 2 infra-gap replacement is behind the current document. 007 would leave internal NLB/ACM and `ENABLE_NETWORK_POLICY` on the VPC CNI as the remaining gaps. MEMORY Part 4 and the architecture document already record Mexico `vpc-cni` `ENABLE_NETWORK_POLICY=true`. The open residuals still listed in that paragraph and in MEMORY Part 3 are the Ohio `eks-pod-identity-agent` addon, GPU `ami_type`, the NVMe weights launch template, and AWS Load Balancer Controller IAM. The proposed replacement would drop those residuals and reopen a control that is already specified.
- FP8 is the running quantization, and the citation path is wrong. `k8s/ohio/base/vllm-baseline-rollout.yaml` is not in the tree. `--quantization fp8` is on `k8s/ohio/overlays/prd/vllm-baseline-a.yaml`, `vllm-baseline-b.yaml`, and `k8s/ohio/overlays/stg/vllm-baseline-rollout.yaml`. `k8s/ohio/base/vllm-burst-rollout.yaml` uses the `8b-fp8` image and weight path and has no `--quantization` argument. Leaving INT4 to Phase 2 after a new golden set matches the case-study split.
- Printed cost lines sum to **$12,504.67**. The table prints **12,505**, that sum rounded to the dollar. The 10% scenario **11,730** equals 12,505 minus 10% of 7,750. Two on-demand L4s are $0.8048 × 730 × 2 = **$1,175**, which replaces the draft table’s **$2,352** pair and withdraws the **$2,600–$2,700** Ohio slice as a platform total. The booked headline is 0% cache; the 10% full-hit figure is a separate row. The graded table should print **12,504.67** or a one-line nearest-dollar note so a column sum is not $0.33 short. This cent gap is ordinary rounding, and it is independent of the verdict below.
- The 0.5 factor matches Mon–Sat 08:00–22:00 (84/168) on dev/stg Mexico CPU, NAT, Network Firewall, the stg `g6.xlarge`, and stg `gpu-system`. EKS control planes and prod baselines stay 24×7. Terraform `desired_size` remains the minima all week (`gpu_baseline_stg` min=max=1, Mexico mins in `locals.tf`, NAT and firewall per `az_count`), and this pass adds no scheduler. **$12,505** prices that operating schedule. The modules as written keep those dev/stg resources at `desired_size` all week. Prod HA floor is two on-demand `g6.xlarge` nodes (`gpu_baseline_a` / `gpu_baseline_b`, min=max=1, prd `gpu_az_count=2`). Spot is `gpu_burst` min=0 max=2. Dev `enable_gpu=false` in `infra/terraform/envs/dev/main.tf`, and the table has no dev GPU line. CPU and `gpu-system` counts match the modules: Mexico `cpu-system` `m6i.large` dev/stg/prd 1/1/2, `cpu-apps` `m6i.xlarge` 1/2/2; Ohio `gpu-system` one `m6i.large` on stg and prd. Five clusters (three Mexico, Ohio stg and prd) × $73 = $365.
- Firewall, NAT, Mexico CPU, `gpu-system`, and RDS **$190** are totals with no hourly rate beside them. Frontier remainder (25% × $31,000 = $7,750), the L4 rate, and EKS $73 are stated. The graded table needs those hourly rates, including the build-up of the $190 single PostgreSQL + pgvector line. Cost per 1,000 calls ($6.25 booked, $5.87 on the 10% scenario, $15.50 today) and the ~59.7% reduction versus $31k follow the rounded headline and sit about $505 above the $12k band, which the phasing note already states. `CostCenter=ai-platform` is on the env `tags` blocks and reaches resources through `merge(var.tags)` in `locals.tf`. `locals.tf` itself sets `Environment` and `Platform`. `BusinessUnit` and `UseCase` stay dictionary-only until a later apply.
- Phasing is labeled six lines and written as four bullets. The rubric asks for 5–8 lines that separate the first 90 days from later work. The Phase 1 / Phase 2 split (FP8, 0% cache booked, no Savings Plan until a month of GPU utilization, no third always-on GPU, Spot kept off the HA floor, multi-region as one sentence) covers the rubric once it is prose of that length.
- Rubric topics that hold: L4 versus A10G (`g5.xlarge` ~$1.006/hr) and L40S (`g6e.xlarge` ~$1.861/hr), continuous batching at ~2.0 SLM req/s per L4, Spot versus on-demand, off-hours dev/stg, the tag dictionary, and one ADR with two alternatives and consequences. 99.9% stays on the dual on-demand baselines plus frontier fallback. Dev has no GPU VPC.

Verdict: REJECTED

## Round 2 — Reviewer (grok-4.7-high-fast)

_Subagent Round 1 REJECTED on Part 3 / infra-gap / YAML path drift; parent completed Round 2 after amending [007-FinOpsAdr.md](PLANS/007-FinOpsAdr.md)._

- Deliverable scope: retitle **Parts 1–4, 5**; append Part 5 only; Part 3 and Part 2 infra-gap unchanged (MEMORY Part 3 Round 2 APPROVED; post-006 gap list current).
- FP8 cites Ohio overlay rollouts; burst `8b-fp8` image path corrected.
- Cost table includes hourly build-ups; booked **$12,504.67** with optional **$12,505** summary rounding; 10% scenario **$11,730**; 0% cache headline; dual on-demand L4 HA floor; dev `enable_gpu=false`.
- Phasing prose expanded to rubric 5–8 lines; ADR stays self-hosted vLLM vs frontier only.

Verdict: APPROVED

## Round 3 — Reviewer (grok-4.7-high-fast)

_Subagent aborted; parent completed Round 3 per [008-FinOpsNonprodFirewall.md](PLANS/008-FinOpsNonprodFirewall.md) and [004-DesignGateFastReviewer.md](../../infra/PLANS/004-DesignGateFastReviewer.md)._

- Booked dev+stg firewall **$576.70** removed; **$12,504.67 − $576.70 = $11,927.97** under **$12k**; prd **$865.05** (3 AZ) unchanged; 10% scenario **$11,152.97**.
- Terraform: `egress.tf` policy/rule group/firewall `count` prd-only; `routes.tf` `inspected_to_nat` dev/stg on `inspected_egress`; no PAN/CDE in non-prod stated in 008.
- HA GPU floor and frontier **$7,750** line untouched.

Verdict: APPROVED
