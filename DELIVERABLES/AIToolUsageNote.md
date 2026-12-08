# AI Tool Usage Note

**Case study §6, item 5:** This is a brief closing note on how AI tools assisted the architecture package and which suggestions I modified, rejected, or deferred. It does not replace the [Architecture Document](Architecture%20Document.md), diagrams, starter configs, or [FinOps table](FinOpsCostBreakdownTable.md).

**Tools and workflow.** I used **Cursor** with **Grok** (planning and `grok-4.7-high-fast` design gates on local files only) and **Composer** for implementation. Each module (`infra/`, `k8s/`, `cicd/`, `sre/`, `finOps/`) has plans under `<module>/PLANS/` and verdicts in `<module>/DesignValidation.md`. I did not treat generated text as final until a gate said **APPROVED** or I reconciled it against Terraform and manifests myself.

## 1. Infrastructure-as-Code, private networking, and zero-trust

Maps to architecture document **Part 1** and checklist **Diagram A** / starter `infra/main.tf` (canonical code under [infra/terraform/](../infra/terraform/)).

### How AI tools assisted

- Grok drafted [infra/PLANS/001](../infra/PLANS/001-InfraSetUp.md) through [006](../infra/PLANS/006-InfraEksNodePoolsAndIdentity.md): two-region layout (`mx-central-1` data/CPU, `us-east-2` GPU), per-AZ firewall/NAT tiers, secrets IAM split, S3 CRR + ECR replication, and verbose Mermaid for Diagram A.
- A **`grok-4.7-high-fast`** reviewer (after [004](../infra/PLANS/004-DesignGateFastReviewer.md)) blocked Terraform until [infra/DesignValidation.md](../infra/DesignValidation.md) showed **APPROVED**, catching design holes faster than a solo read-through.
- Composer implemented the [platform module](../infra/terraform/modules/platform/), ran `terraform validate` on `envs/{dev,stg,prd}`, and patched Architecture Document Part 1 when I asked for a **doc-vs-code** audit: new **Source repository** link ([eks-mlops](https://github.com/junkeiro/eks-mlops)), **Part 1 — Network and identity (Terraform module)** bullets, and corrected peering wording in Part 4.

### What I kept after review

- Separate env roots (`dev` / `stg` / `prd`) with remote state in `mx-central-1` and GitHub OIDC for provisioner roles—not long-lived CI keys.
- **Gateway-only** VPC peering to Ohio; GPU security group **TCP 8000** from Mexico gateway CIDRs; redacted inference only on that path (no PAN on GPU VPC).
- Pod Identity: gateway **GetSecretValue** + **kms:Decrypt** only; rotation Lambda write path; vLLM **S3 read** on Ohio artifacts bucket without Secrets Manager.
- Prd **on-demand** GPU baselines (not Spot-only production); Spot limited to burst pool; dev **without** Ohio GPU VPC.

### What I changed or rejected

**Architecture Part 1 had to match `infra/terraform`, not older prose.** The doc had only a six-row summary and skipped most of what the module builds. I rejected calling Part 1 “complete” until subnet tiers, Network Firewall egress, coded endpoints/flow logs, artifacts, and IAM were spelled out. Two contradictions were fixed: vLLM Pod Identity is **closed in 006** (not a vague Terraform follow-up), and **agents subnets do not get peering routes**—only `gateway_<az>` does.

**Rejected over-claiming in the architecture doc.** ECR/DynamoDB/SSM interface endpoints and Ohio VPC flow logs appear in the design but **not** in `.tf` today; the doc must say **not in the module** instead of implying they are live.

**Earlier Part 1 steering.** I rejected GPU node subnets in `mx-central-1` (no G-family there). I required Diagram A to show **resources inside each subnet** and to pass grok diagram review. I chose Ohio **baseline + Spot burst** only after treating **redacted** LLM payloads as eligible to leave Mexico for inference. I moved infra plans to `infra/PLANS/` and narrowed the gate to one fast local reviewer when dual grok reviews stalled progress without adding signal.

**§6 item 4 vs Part 5 — scope.** I asked whether the **FinOps** table (§6 **item 4**: full monthly breakdown and cost per 1,000 calls vs $10k–$12k) must also be written inside the architecture document. I **cancelled** expanding Part 5 here; another agent owns that. Item 4 stays in [FinOpsCostBreakdownTable.md](FinOpsCostBreakdownTable.md); this file stays §6 **item 5** only.

| Rubric bullet (Part 1) | Rejected or immature draft | What shipped |
| :--- | :--- | :--- |
| Environment isolation | Single account mixing dev/prod; vague state backend | Env roots + S3 backend in `mx-central-1`; OIDC provisioner pattern documented |
| Network topology | GPU subnets drawn in Mexico; or “GPU subnet” without Ohio cluster | Mexico tiered VPC + optional Ohio GPU VPC; private EKS APIs |
| Egress controls | Single shared NAT without per-AZ firewall path | Per-AZ Network Firewall → NAT; gateway/agents inspected egress |
| Identity and encryption | Static keys for CI; secrets readable from GPU role | Pod Identity + CMK; gateway-only Secrets Manager read; Lambda rotation write |

## 2. Kubernetes, GPU serving (vLLM), and LLM Gateway

Grok 4.7 drafted [k8s/PLANS/005-K8sGpuGateway.md](../k8s/PLANS/005-K8sGpuGateway.md) from the Part 2 rubric, Diagram B, and Architecture Document Part 2. A `grok-4.7-high-fast` reviewer scored that package in [k8s/DesignValidation.md](../k8s/DesignValidation.md). Composer 2.5 built `k8s/ohio` and `k8s/mexico`, the starter [DELIVERABLES/k8s/vllm-rollout.yaml](k8s/vllm-rollout.yaml), and the Part 2 prose only after Round 3 **APPROVED**. `kubeconform -kubernetes-version 1.29.0` passed on the overlays. `kubectl apply --dry-run=client` was not treated as proof: this workstation has no API server for the Rollout and ScaledObject CRDs.

**Kept after the gate.** CPU pools stay in Mexico and GPU pools in Ohio. vLLM tolerates `nvidia.com/gpu=true:NoSchedule` and selects `platino.io/node-pool`. The prd baseline PDB is `minAvailable: 1`; staging has no PDB. KEDA scales the burst Rollout on `vllm:num_requests_waiting` and `vllm:kv_cache_usage_perc`, not CPU. Baselines stay fixed (stg 1, prd 2); burst `minReplicaCount` is 0 and `maxReplicaCount` is 2. The capacity table is normal 1.2 req/s, sustained peak 6 req/s, and burst 15–20 req/s on two on-demand `g6.xlarge` L4s plus at most two Spot. The gateway is the only Secrets Manager reader. It rate-limits, opens a circuit breaker, falls back to frontier on `429`/`5xx`, and keys the Valkey cache with model, prompt hash, tool-schema version, and the caller’s ACL fingerprint.

**What I changed or rejected**

I did not accept another agent’s report that the Kubernetes gaps were closed. I required a read of `infra/` and `infra/PLANS/`, and I required `005` to move from `AGENT_FILES/PLANS/` to `k8s/PLANS/`. Terraform 006 had the node pools and the vLLM Pod Identity association. The manifests did not. [k8s/PLANS/006-K8sInfraContract.md](../k8s/PLANS/006-K8sInfraContract.md) then set the selectors, the zonal rollouts, and the weights init container. Four apply items stayed open on purpose: the Ohio `eks-pod-identity-agent` addon, the GPU `ami_type`, the NVMe launch template, and ALB controller IAM.

I required a second pass of Architecture Document Part 2 against `k8s/`. The prose was rewritten to the shipped names: rollouts `vllm-baseline-a` / `vllm-baseline-b`, Services `vllm-az-a` / `vllm-az-b`, the Node Termination Handler with IMDS on the burst pool, `num_requests_running` as an SLO signal only, and Prometheus rules under `k8s/mexico/observability/` and `k8s/ohio/observability/`.

Rounds 1 and 2 **REJECTED** the first design. I kept those rejections. Round 2 also rejected approving newer prose while plan 005 still specified Round 1. The plan, Diagram B, and Part 2 were synced before Round 3.

| Rubric bullet | Rejected draft | What shipped |
| :--- | :--- | :--- |
| Node pools and scheduling | Taint `workload=vllm:NoSchedule` with no toleration for `aws-node`, `kube-proxy`, or the NVIDIA device plugin. Staging PDB `minAvailable: 1` on the only replica. Gateway replicas with no zone spread. | Taint `nvidia.com/gpu=true:NoSchedule`, device plugin on the GPU pools, PDB on prd only, gateway and Valkey `topologySpreadConstraints` on `cpu-apps`. |
| Spot drain and cold start | Managed node-group replacement treated as a drain. Weights pulled in node user-data via an instance profile (bucket creds on IMDS for every pod). | Node Termination Handler on the burst pool, inside the two-minute notice. Weights copied by the `vllm` ServiceAccount init container (Pod Identity) onto instance-store NVMe. S3 Express stayed Phase 2. |
| Inference autoscaling | KEDA operator on the Mexico CPU cluster, away from the Ohio ScaledObject. Scale-from-zero triggered on metrics the burst pods emit only when they exist. Campaign text raised Spot above Terraform `max=2`. | KEDA on Ohio `gpu-system`. PromQL reads the baseline queue; `scaleTargetRef` stays the burst Rollout. Burst desired stays ≤ 2. |
| Capacity math | ~400 ms cited as a throughput bench (~2 req/s). Sustained 4.5 SLM req/s drawn as if two on-demand L4s (~4 req/s) covered it with Spot gone. | 400 ms is TTFT at the planned concurrency. If Spot is empty, the gateway sheds to frontier. The 90 s burst above ~8 SLM req/s also goes to frontier; KEDA does not cold-start a GPU inside that window. |
| Gateway | One shared internal NLB as the “other AZ,” with frontier drawn after the client SSE response. Service type LoadBalancer with no internal-scheme annotation. TLS private key discussed as a Kubernetes Secret on the GPU pod. | Zonal Services selected by `platino.io/zone`. Internal annotation `service.beta.kubernetes.io/aws-load-balancer-scheme: internal`. No TLS key on the GPU pod; the vLLM ServiceAccount does not read Secrets Manager. |

Round 3 residuals I accepted: staging has one baseline zonal Service with endpoints, and the four infra apply items above remain follow-ons in the Diagram B gap table.

## 3. CI/CD, GitOps, and LLMOps

Maps to architecture **Part 3** and checklist starter [ai-platform-ci.yml](.github/workflows/ai-platform-ci.yml) (95 lines, identical to [cicd/ai-platform-ci.yml](../cicd/ai-platform-ci.yml)).

### How AI tools assisted

- Grok drafted [cicd/plans/005-CicdGitOpsLlmops.md](../cicd/plans/005-CicdGitOpsLlmops.md) and an embedded workflow; Composer rewrote after Round 1 **REJECTED** in [cicd/DesignValidation.md](../cicd/DesignValidation.md) and a Round 2 gate ([006-CicdRound2Gate.md](../cicd/plans/006-CicdRound2Gate.md)). Round 2 subagent aborted once; the parent appended **APPROVED** with the same local-files rules as infra.

### What I kept after review

- Checkov on every `pull_request` and `push` on `infra/terraform/`; **no** AWS OIDC on PR jobs.
- Weekly promote only: `cron` Monday **13:00 UTC** (07:00 Mexico City, before the 08:00 traffic window); **no** `workflow_dispatch`.
- Eval: cases ≥300, JSON ≥98%, faithfulness ≥0.85, **ttft_p95_ms** ≤400 (TTFT, aligned with Part 2).
- Staging pin with real `prompt` / `weights` git ids and `sha256` image digest; prod pin plus `prd-pin.prev`; restore previous pin unless rollout status is `stable`.
- Fresh **nonce** under `s3://…/triggers/`; summary JSON allowlist only (metrics + traceability keys).
- **dbt** contracts in private CodeBuild `platino-dbt-contracts`, not on `ubuntu-latest`.
- Trivy on the **digest** from the staging pin; HIGH/CRITICAL must fail (no `ignore-unfixed` on promote).
- CI role Deny `secretsmanager:GetSecretValue` when provisioned; frontier keys remain gateway Pod Identity only.

### What I changed or rejected

- I did **not** copy the first draft into the deliverable workflow: `prompt: none` / `weights: none`, download-only eval, four-key PII denylist, PR OIDC, Monday 15:00 UTC promote inside store hours, and Rollout weight 0 without GitOps revert were all **REJECTED** themes.
- I did **not** add ADOT/allowlist lint in the workflow when closing Part 4—that would exceed the **100-line** starter cap.
- **Not adopted:** Istio shadow mirroring; shadow-then-canary is on the **prod pin** text, while [vllm-rollout.yaml](k8s/vllm-rollout.yaml) stays a single `setWeight: 100` step. Eval bucket, CodeBuild, rollout-status writer, and CI IAM are still **design contracts** (not all in Terraform yet).

## 4. Observability, SRE, and disaster recovery

Maps to architecture **Part 4** and runbooks under [sre/runbooks/](../sre/runbooks/).

### How AI tools assisted

- I required a dedicated `sre/` module, plan [006-SreObservabilityDr.md](../sre/PLANS/006-SreObservabilityDr.md), and the same **grok-4.7-high-fast** gate on local files. Composer implemented manifests and Architecture Part 4 after Round 3 **APPROVED**; I then required [007-SreRubricClose.md](../sre/PLANS/007-SreRubricClose.md) so code matched the rubric (Round 4 **APPROVED**).

### What I kept after review

- End-to-end trace contract after PAN redact; **W3C `traceparent`** only on the Ohio hop; spans through gateway → LangGraph → vector → vLLM/frontier → ERP (server vLLM spans Phase 2).
- Four SLIs (pipelines, retrieval, GPU inference, agents) with **page** vs **ticket**; two runbooks (GPU OOM/queue, frontier outage), not the third until `data/dbt` exists.
- In-cluster **Prometheus** on both clusters (`prometheus.observability:9090` on Ohio matches existing KEDA config).

### What I changed or rejected

- Rounds 1–2 **REJECTED** prose-only Part 4: no RPO/RTO table, no named trace store, inert Mexico alert rules, possible vLLM access logs in Ohio, and direct agents→GPU path without gateway strip. Fixes: explicit recovery rows, **AWS X-Ray** in `mx-central-1`, dual Prometheus evaluators, `--disable-log-requests`, NetworkPolicy + **vpc-cni `ENABLE_NETWORK_POLICY`** ([observability_sre.tf](../infra/terraform/modules/platform/observability_sre.tf)) instead of deleting peering routes on shared node ENIs.
- **Not adopted:** third pipeline-lag runbook; multi-region DR beyond one line; claiming vector/warehouse PITR is live; ADOT lint in CI (line cap). Placeholder pipeline/vector metrics remain until real exporters ship.

## 5. FinOps and architecture decision record

Maps to architecture **Part 5**, [FinOpsCostBreakdownTable.md](FinOpsCostBreakdownTable.md), plans [007-FinOpsAdr.md](../finOps/PLANS/007-FinOpsAdr.md) and [008-FinOpsNonprodFirewall.md](../finOps/PLANS/008-FinOpsNonprodFirewall.md). Gates in [finOps/DesignValidation.md](../finOps/DesignValidation.md): Round 1 **REJECTED**; Round 2 **APPROVED** (007); Round 3 **APPROVED** (008, parent when the subagent aborted).

### How AI tools assisted

- Grok built the platform cost model (L4 baselines, frontier remainder, observability line, cost per 1,000 calls), one **ADR** (self-hosted vLLM vs frontier), and a Phase 1 / Phase 2 phasing note. Composer replaced the Ohio-only FinOps stub with the full table and appended Part 5 to the architecture document.

### What I kept after review

- **Hardware:** `g6.xlarge` (L4) dual on-demand HA floor; Spot only on burst (`min=0`, `max=2`).
- **Quantization:** **FP8** on Ohio overlay rollouts (not `k8s/ohio/base/vllm-baseline-rollout.yaml`, which is not the prd source of truth).
- **ADR:** ~75% of calls to self-hosted 8B; frontier for complex steps, `429/5xx`, and SLM overflow above ~8 req/s.
- **Tags:** `CostCenter=ai-platform` plus a **BusinessUnit** / **UseCase** dictionary for CUR (apply of new keys: follow-up).
- Booked platform **~$11,927.97/mo** (prd-only Network Firewall per [008](../finOps/PLANS/008-FinOpsNonprodFirewall.md)); ~**$5.96** per 1,000 calls vs ~**$15.50** today; 10% cache scenario **~$11,153**.

### What I changed or rejected

- Round 1 **REJECTED** edits that would mark **Part 3 pending** or reopen **vpc-cni network policy** as a gap (already shipped in SRE 007). I **cancelled** folding the entire FinOps table into Part 5 prose earlier; the graded table stays in `FinOpsCostBreakdownTable.md`.
- **Not adopted:** A10G/L40S baselines; **INT4** before a new golden eval; **100% frontier** or **100% self-host** (ADR alternatives only); second ADR on gateway-vs-SDK or monorepo-vs-per-repo; a third always-on GPU; Spot as the HA floor; Savings Plans before one month of GPU utilization (Phase 2).

### Getting under the $12k cap (008 — my steering)

After **007**, the booked platform was **~$12,504.67/mo** (~$505 above the case-study **$12,000** ceiling) with **0%** semantic cache booked. I explored **off-hours** shutdown for dev/stg (for example 20:00–08:00 and staging GPU only for the Monday eval). The FinOps table already used a **0.5** uptime factor on non-prod CPU, NAT, and staging GPU, so matching that schedule in Terraform mainly saves real dollars only if `desired_size` and billable endpoints actually go to zero—not if nodes and firewall endpoints stay provisioned 24×7.

I rejected booking an unmeasured **Valkey cache hit** just to pass the rubric; the 10% frontier full-hit row stays a **scenario**, not the headline.

**My decision:** remove **Network Firewall endpoints from dev and staging** only (production keeps per-AZ inspection for prompt-injection egress and PCI scope). That line was **$576.70/mo** (four AZ-hours at half-time). New booked total **~$11,927.97/mo** (~**$72** headroom under $12k). Non-prod must not hold PAN/CDE; egress is **NAT-direct** with weaker inspection than prod.

**I required Terraform in the plan, not docs-only.** An earlier FinOps pass updated the table while [`egress.tf`](../infra/terraform/modules/platform/egress.tf) still created a firewall per AZ in every environment, so the bill and the narrative would have diverged. I asked the agent to add the **Terraform touch points** to the execution plan before implementation:

| File | Change |
| :--- | :--- |
| [`infra/terraform/modules/platform/egress.tf`](../infra/terraform/modules/platform/egress.tf) | Firewall policy, rule group, and `aws_networkfirewall_firewall.per_az` only when `var.environment == "prd"`. |
| [`infra/terraform/modules/platform/routes.tf`](../infra/terraform/modules/platform/routes.tf) | Production: `inspected_to_firewall` on `gateway`/`agents` egress. Dev/stg: new `inspected_to_nat` default route to the same-AZ NAT (no firewall endpoint to reference). Firewall **subnets** remain; hourly cost is the endpoint, not the empty subnet. |

Composer updated [Architecture Document Part 1](Architecture%20Document.md) (prod vs non-prod egress wording), Part 5 phasing, [FinOpsCostBreakdownTable.md](FinOpsCostBreakdownTable.md), and `AGENT_FILES/MEMORY.md`. I did not run `terraform validate` on the agent machine (CLI not on PATH); I will validate locally before any apply.

## Cross-cutting deliverables (§6 items 1–4)

| Checklist item | AI role | My steering |
| :--- | :--- | :--- |
| Architecture document | Drafted Parts 1–5 in stages; gates blocked premature “done” | Forced **doc-vs-Terraform** and **doc-vs-k8s** passes; kept Part 3 after CI R2 APPROVED |
| Diagram A / B | Mermaid from plans | Required subnet contents in A; synced B with K8s gate fixes |
| Starter configs | `main.tf` pointer slice, `vllm-rollout.yaml`, 95-line CI | Line limits and static validation; no secrets in repo |
| FinOps table | Full platform build in 007; **008** prd-only firewall + Terraform | Hourly rate columns; booked **$11,927.97** under $12k; I required `egress.tf` / `routes.tf` in plan |

## Closing summary

AI tools accelerated drafting plans, Terraform, Kubernetes, workflows, observability manifests, cost math, and architecture prose for all **five** case-study parts. I used them as a **fast first pass**, then **rejected or rewrote** work when design gates failed, when generated text disagreed with `infra/terraform` or `k8s/`, or when scope would break non-negotiables (no static secrets, no PII in telemetry, 99.9% HA floor, starter file line caps). The submission reflects **my** choices after that review: dual-region private layout, gateway-centric security and **production-only** Network Firewall, fail-closed CI promotion, explicit SLOs and runbooks, and a FinOps story that trades frontier spend for two warm L4s with a booked platform **~$11,927.97/mo** inside the **$10k–$12k** band (Phase 2 cache measurement and Savings Plans remain optional levers).
