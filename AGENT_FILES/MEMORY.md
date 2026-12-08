# Memory

> Operating context from the case study (sections 1–3) plus repository decisions. Update only for important decisions, constraints, or discoveries — not routine progress.

## 1. Company & Team Snapshot

| Aspect | Current Situation & Context |
| :--- | :--- |
| **Company** | **Almacenes de Platino** — Omnichannel retailer in Mexico (25 physical stores, e-commerce site, mobile app, and proprietary credit card). |
| **Your Role** | **Senior DevOps / Platform Engineer (Data & AI)** — You own infrastructure, deployments, security, observability, and FinOps. You do **not** train or design ML models. |
| **Team Size** | **5 people total** (2 Data Engineers + 2 AI/ML Engineers + You). *Crucial constraint:* Everything you propose must be realistic for a 5-person team to operate. Prefer managed services and defer nice-to-haves to Phase 2. |
| **Current Pain Points** | Single AWS account mixing test & prod data, unstandardized EKS cluster, manual scripts/notebooks, shared static credentials, and zero automated deployment pipelines. |
| **Cloud Preference** | **AWS** (preferred), though GCP or Azure is acceptable if strongly justified. |

## 2. The 5 Core Workloads & Their Biggest Risks

The platform must reliably run five distinct systems:

1. **Data Pipelines (`dbt` + CDC Ingestion)**
   - **What it does:** Pulls Point-of-Sale (POS) and ERP data every 15 minutes (overnight batch + continuous incremental loads; jumps **4x** during sales campaigns).
   - **Main Risk:** If lag exceeds **15 minutes**, AI agents give customers outdated inventory answers.

2. **RAG Search & Context Engine**
   - **What it does:** Vector database + metadata search with Role-Based Access Control (RBAC) across product catalogs and internal PDFs. Supports concurrent queries plus incremental re-indexing in **< 30 minutes**.
   - **Main Risk:** Search outages or permission leaks exposing restricted internal documents to the wrong user roles.

3. **Agent Orchestrator (`LangGraph`)**
   - **What it does:** Python services managing multi-step AI agent state, calling ERP/ITSM APIs, and streaming responses over Server-Sent Events (SSE).
   - **Main Risk:** Infinite agent loops, slow ERP timeouts, or prompt-injection/tool-calling abuse.

4. **Self-Hosted Small Language Model (SLM)**
   - **What it does:** Runs an **8B-parameter open model** via **vLLM** on GPUs (target **P95 latency < 400 ms**).
   - **Main Risk:** Paying for idle GPUs, GPU Out-Of-Memory (OOM) crashes, and slow cold starts during traffic spikes.

5. **LLM Gateway**
   - **What it does:** Central proxy routing traffic between expensive frontier models and your self-hosted 8B SLM, handling fallbacks and caching. Target interactive latency: **P95 < 3.5 s** and **Time-To-First-Token (TTFT) < 1.2 s**.
   - **Main Risk:** Rate limits (`HTTP 429`), external provider outages, and runaway API token bills.

## 3. Traffic Numbers & Cost-Reduction Math

### Traffic Profile

- **Monthly Volume:** ~450,000 agent flows/month (~2,000,000 total LLM calls/month, averaging ~4.5 steps per flow).
- **Normal Hours:** ~80% of traffic happens **Monday–Saturday, 08:00–22:00** (~1.2 requests/sec average).
- **Peak Campaigns (Paydays, Hot Sale, Buen Fin):**
  - **Sustained peak:** ~6 requests/sec.
  - **Short bursts:** 15–20 requests/sec lasting ~90 seconds.

### The Cost Challenge (~65% Savings Target)

- **Current Spend:** **~$31,000/month** (100% frontier models, ~3,500 input / ~350 output tokens per call, no prompt caching).
- **Target Spend:** **$10,000–$12,000/month** (a **60%–68% reduction**) covering *everything*: GPUs, CPU nodes, LLM Gateway, observability, data services, and remaining frontier API calls.
- **Key Lever:** **65%–75%** of calls (~800 input / ~150 output tokens) are simple enough to offload to your self-hosted **8B SLM**:
  - FP16 footprint: ~16 GB VRAM
  - FP8 footprint: ~9 GB VRAM
  - 4-bit quantized footprint: ~5–6 GB VRAM

## Decisions & constraints (project)

- **Jira:** not used for this project.
- **Git:** branch `master`; remote `origin` → `https://github.com/junkeiro/eks-mlops.git`.
- **Agent workflow:** Grok 4.7 authors plans; Composer 2.5 executes them. Per-part plans live under each **module** directory (see below); repo scaffold plan `AGENT_FILES/PLANS/000-InitialPlan.md`.
- **Design gate:** one `grok-4.7-high-fast` reviewer; local files only; module-level verdict files (e.g. `infra/DesignValidation.md`, `k8s/DesignValidation.md`, `cicd/DesignValidation.md`, `sre/DesignValidation.md`).
- **Layout:** `AGENT_FILES/` = memory, tasks, handoff, and cross-cutting `PLANS/` (e.g. `000-InitialPlan.md`). **Section 6 submission package** = `DELIVERABLES/` (architecture doc, diagrams, graded starters, FinOps table, AI note — per [case study §6](../almacenes-de-platino-devops-case-study.md)).
- **Section 4 rules:** enforced via `.cursor/rules/non-negotiable-platform.mdc` (not duplicated here).

## Module layout (section 5 sub-tasks → directories)

Each **section 5 architecture part** is owned by a **module directory** at the repo root. Work artifacts for that part live under `<module>/`; execution plans under `<module>/PLANS/` (serialized names: **`NNN-PascalCaseName.md`**, same convention as [AGENT_FILES/PLANS/000-InitialPlan.md](PLANS/000-InitialPlan.md) — three digits, hyphen, PascalCase logical name).

| Part | Module dir | Plans | Primary deliverable ties ([§6 checklist](../almacenes-de-platino-devops-case-study.md)) |
| :--- | :--- | :--- | :--- |
| **1** — IaC, private networking, zero-trust | [`infra/`](../infra/) | `infra/PLANS/` | Diagram A; starter [`DELIVERABLES/infra/main.tf`](../DELIVERABLES/infra/main.tf) (canonical Terraform under `infra/terraform/`); Architecture doc Part 1 |
| **2** — Kubernetes, GPU vLLM, LLM Gateway | [`k8s/`](../k8s/) | `k8s/PLANS/` | Diagram B; starter [`DELIVERABLES/k8s/vllm-rollout.yaml`](../DELIVERABLES/k8s/vllm-rollout.yaml); Architecture doc Part 2 |
| **3** — CI/CD, GitOps, LLMOps | [`cicd/`](../cicd/) | `cicd/plans/` *(existing; same `NNN-Name.md` pattern)* | Starter [`DELIVERABLES/.github/workflows/ai-platform-ci.yml`](../DELIVERABLES/.github/workflows/ai-platform-ci.yml); working copy `cicd/ai-platform-ci.yml`; Architecture doc Part 3 |
| **4** — Observability, SRE, DR | [`sre/`](../sre/) | `sre/PLANS/` | Runbooks `sre/runbooks/`; Architecture doc Part 4 |
| **5** — FinOps & ADR | **`finOps/`** *(to be created for Part 5)* | `finOps/PLANS/` | [`DELIVERABLES/FinOpsCostBreakdownTable.md`](../DELIVERABLES/FinOpsCostBreakdownTable.md); Architecture doc Part 5 |

**Cross-module §6 items** (not a single module root): unified [`DELIVERABLES/Architecture Document.md`](../DELIVERABLES/Architecture%20Document.md) and [`DELIVERABLES/AIToolUsageNote.md`](../DELIVERABLES/AIToolUsageNote.md).

## Key discoveries

_(none recorded yet)_

## Part 1 infrastructure (001 — post Round 3 APPROVED)

| Item | Value |
|------|--------|
| Mexico region | `mx-central-1` (dev/stg 2 AZ; prd 3 AZ) |
| GPU region | `us-east-2` Ohio (prd 2 AZ baselines + Spot burst; stg 1 node; dev no GPU VPC) |
| Inter-region | VPC peering from **gateway** subnets only; TLS vLLM **TCP 8000** |
| State / CI | S3 backend **must** be `mx-central-1`; GitHub OIDC → provisioner role |
| Terraform | [infra/terraform/](../infra/terraform/) env roots `dev`, `stg`, `prd` |
| Ohio FinOps slice (Part 1) | ~**$2.6k–$2.7k/mo** (2 prd + 1 stg on-demand + Spot burst) |
| Design gate | Round 3–4 **APPROVED**; see [infra/DesignValidation.md](../infra/DesignValidation.md) |
| EKS node pools (006) | MX: `cpu-system`, `cpu-apps`; OH: `gpu-system`, `gpu-baseline` (per AZ prd), `gpu-burst` SPOT; label `platino.io/node-pool`; GPU taint `nvidia.com/gpu=true:NoSchedule` |
| vLLM identity contract | Namespace `inference`, ServiceAccount **`vllm`** → Pod Identity S3 read on Ohio artifacts bucket (no Secrets Manager) |

## Part 2 Kubernetes / vLLM / gateway (005 — Round 3 APPROVED)

| Item | Value |
|------|--------|
| Clusters | Mexico `platino-<env>-mx` (gateway, Valkey, agents); Ohio `platino-<env>-mx-gpu` (vLLM stg/prd) |
| GPU pools | `nvidia.com/gpu=true:NoSchedule`; baseline ON_DEMAND (prd 2 AZ), burst SPOT 0–2 + NTH |
| Autoscaling | KEDA on **Ohio**; ScaledObject on burst; PromQL on **baseline** `vllm:*` metrics |
| Capacity | Normal 0.9 SLM req/s → 2 OD; peak 4.5 → 2 OD + warm burst; burst >~8 SLM req/s → frontier |
| TTFT target | P95 &lt; 400 ms = TTFT (not full generation); ~2.0 SLM req/s per L4 planning rate |
| Manifests | [k8s/](../k8s/) Kustomize; plans [k8s/PLANS/005](../k8s/PLANS/005-K8sGpuGateway.md), [006 contract](../k8s/PLANS/006-K8sInfraContract.md) |
| Scheduling contract | `platino.io/node-pool` + `platino.io/zone` = `a`/`b` on pods; prd zonal Rollouts `vllm-baseline-a`/`b`; gateway/Valkey on `cpu-apps` |
| Weights S3 | `platino-<env>-model-artifacts-us-east-2/llama-8b-fp8/` via ConfigMap + init; SA `vllm` + Pod Identity (006) |
| Design gate | Rounds 1–2 REJECTED; Round 3 **APPROVED** — [k8s/DesignValidation.md](../k8s/DesignValidation.md) |

## Part 3 CI/CD / LLMOps (005 amended — Round 2 APPROVED)

| Item | Value |
|------|--------|
| PR gate | Checkov only on `infra/terraform` (no AWS OIDC on pull_request) |
| Weekly promote | Cron `0 13 * * 1` (07:00 America/Mexico_City); **no** workflow_dispatch |
| Eval thresholds | cases ≥300, `json_valid_rate` ≥0.98, `faithfulness` ≥0.85, `ttft_p95_ms` ≤400 |
| Eval bucket | `s3://platino-eval-mx-central-1` — triggers + allowlisted summaries + rollout-status |
| CI role | `vars.AWS_CI_ROLE_ARN`; **Deny** `secretsmanager:GetSecretValue` when provisioned |
| Workflow | [cicd/ai-platform-ci.yml](../cicd/ai-platform-ci.yml) (95 lines); gate [cicd/DesignValidation.md](../cicd/DesignValidation.md) R2 APPROVED |
| dbt | CodeBuild `platino-dbt-contracts` in private VPC |
| Infra residuals | Ohio `eks-pod-identity-agent` addon; GPU `ami_type`; NVMe LT; ALB controller IAM |

## Part 4 observability / SRE / DR (006 — Round 3 APPROVED)

| Item | Value |
|------|--------|
| Traces | W3C at gateway; ADOT → CloudWatch `mx-central-1`; Ohio metrics-only |
| Prometheus | In-cluster per cluster; KEDA uses Ohio `prometheus.observability:9090` |
| SLIs | Four domains in Architecture Part 4; `PrometheusRule` in `k8s/mexico` + `k8s/ohio` |
| Runbooks | [sre/runbooks/](../sre/runbooks/) GPU queue + frontier outage |
| Design gate | R1–2 REJECTED; R3–4 **APPROVED** — [sre/DesignValidation.md](../sre/DesignValidation.md) |
| Enforcement | Mexico `vpc-cni` `ENABLE_NETWORK_POLICY`; X-Ray via ADOT Pod Identity; SNS `sre_page_sns_topic_arn` |
| Gateway OTLP | `OTEL_*` → `adot-collector.observability:4317`; Alertmanager page/ticket on both clusters |

## Part 5 FinOps / ADR (007 — Round 2 APPROVED)

| Item | Value |
|------|--------|
| GPU SKU | `g6.xlarge` (L4); reject A10G/L40S on $/HA floor |
| Quantization | FP8 live; INT4 Phase 2 after eval |
| HA floor | 2× on-demand L4 (1/AZ); Spot burst only |
| ADR | Self-hosted vLLM for ~75% calls vs 100% frontier (~$31k) |
| Booked platform | **$11,927.97/mo** (0% cache); **within $12k** cap |
| Non-prod firewall | **None** in dev/stg Terraform; prd 3 AZ; no PAN in non-prod |
| Scenario | 10% frontier full-hit → **~$11,153** |
| $/1k calls | **$5.96** booked; **$15.50** today |
| Design gate | R2–3 **APPROVED** — [finOps/DesignValidation.md](../finOps/DesignValidation.md); plan [008](../finOps/PLANS/008-FinOpsNonprodFirewall.md) |
| Deliverables | Architecture Part 5; [FinOpsCostBreakdownTable.md](../DELIVERABLES/FinOpsCostBreakdownTable.md) |