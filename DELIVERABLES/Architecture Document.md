# Architecture document (draft — Parts 1–4, 5)

## Assumptions (submission budget: max 10 lines in final PDF)

1. **PAN does not travel to GPU clusters;** only redacted payloads over peering **TLS TCP 8000**. Production keeps **one warm on-demand GPU in each of two Ohio AZs** when frontier providers fail; Spot is burst only.
2. **SLM P95 &lt; 400 ms** means **time-to-first-token (TTFT)** at planned concurrency (~2 req/s per L4), not full completion latency; gateway end-to-end stays **P95 &lt; 3.5 s**.
3. **75%** of LLM calls offload to the 8B SLM (~800 input / ~150 output tokens per call); capacity plan uses **2.0 SLM req/s per `g6.xlarge` L4** (FP8, continuous batching).

## Source repository

Full implementation: [https://github.com/junkeiro/eks-mlops](https://github.com/junkeiro/eks-mlops) — Terraform under `infra/terraform/`; this document under `DELIVERABLES/`.

## Part 1 — Official sources

- [AWS Global Infrastructure / regions](https://aws.amazon.com/about-aws/global-infrastructure/regions/) — `mx-central-1` primary, `us-east-2` GPU.
- [Amazon EKS Pod Identity](https://docs.aws.amazon.com/eks/latest/userguide/pod-identities.html)
- [VPC peering](https://docs.aws.amazon.com/vpc/latest/peering/what-is-vpc-peering.html)
- [AWS Network Firewall](https://docs.aws.amazon.com/network-firewall/latest/developerguide/what-is-aws-network-firewall.html)
- [Secrets Manager rotation](https://docs.aws.amazon.com/secretsmanager/latest/userguide/rotating-secrets.html)
- [CloudWatch Logs data protection](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/monitor-log-data-patterns.html)
- [S3 cross-region replication](https://docs.aws.amazon.com/AmazonS3/latest/userguide/replication.html)
- [Amazon ECR replication](https://docs.aws.amazon.com/AmazonECR/latest/userguide/replication.html)
- [GitHub OIDC with AWS](https://docs.github.com/en/actions/deployment/security-hardening-your-deployments/configuring-openid-connect-with-amazon-web-services)

## Part 1 — Design summary

| Topic | Choice |
|--------|--------|
| Data / CPU | `mx-central-1`, 2 AZ (dev/stg) / 3 AZ (prd) |
| GPU | `us-east-2`, prd 2× on-demand baseline + Spot burst |
| Connect | VPC peering (gateway subnets only) |
| Secrets | Pod Identity read; Lambda rotation write; CMK |
| State / CI | S3 state in `mx-central-1`; GitHub OIDC, no static keys |
| Code | [infra/terraform/](../infra/terraform/) |

## Part 1 — Network and identity (Terraform module)

Implemented in [infra/terraform/modules/platform/](../infra/terraform/modules/platform/), applied per environment from `infra/terraform/envs/{dev,stg,prd}/` (`backend_region` must be `mx-central-1`).

**Mexico VPC (per AZ):** `public` (NAT + IGW) → `firewall` subnet (hosts Network Firewall endpoint in **production only**; default route to **same-AZ NAT**). **Production:** `gateway` and `agents` use **inspected egress** (default route to **same-AZ Network Firewall**). **Dev/stg:** same tiers route **directly to same-AZ NAT** (no firewall endpoints — FinOps + [`egress.tf`](../infra/terraform/modules/platform/egress.tf)). Non-prod must not process PAN/CDE. `rotation`, `data`, and `endpoints` tiers have no public IP, no NAT default route, and **no** peering to Ohio.

**Ohio GPU VPC (stg/prd):** private `gpu_<az>` and `endpoints_<az>` only (no IGW/NAT). Subnets tagged `kubernetes.io/role/internal-elb=1` for internal NLBs created by Kubernetes.

**Peering:** route entries on **Mexico `gateway_<az>` route tables only** toward the Ohio GPU CIDR. Ohio GPU route tables return traffic only to **Mexico `gateway_<az>` CIDRs**. GPU security group allows **TCP 8000** ingress from those gateway CIDRs.

**VPC endpoints (as coded):** Secrets Manager interface endpoint (TCP 443 from `gateway` + `rotation` subnet CIDRs); S3 **gateway** endpoint associated to inspected egress route tables. ECR API/DKR, DynamoDB interface, and SSM endpoints from the Part 1 design are **not** in the module yet.

**Flow logs (as coded):** **Mexico VPC only** — prd → S3 in `mx-central-1` (retention ≥365 days; Glacier after 90 days); dev/stg → CloudWatch **REJECT** traffic (~30 days). Ohio VPC flow logs to S3 are **not** implemented in Terraform (follow-up).

**Artifacts:** Mexico model-artifacts S3 bucket (versioning, KMS); **CRR** to Ohio GPU bucket when `enable_gpu`; ECR repository `vllm/inference` with replication prefix `vllm` to `us-east-2`.

**EKS:** API endpoints **private only**. Mexico cluster on `agents` subnets; Ohio `platino-<env>-mx-gpu` on `gpu` subnets when `enable_gpu=true` (dev: CPU only, no Ohio VPC). Managed node groups per [006](../infra/PLANS/006-InfraEksNodePoolsAndIdentity.md).

**IAM / Pod Identity:** platform CMK. **Gateway** — namespace `llm-gateway`, SA `llm-gateway`: `secretsmanager:GetSecretValue` + `kms:Decrypt` only. **Rotation Lambda** — `GetSecretValue`, `PutSecretValue`, `UpdateSecretVersionStage`, `DescribeSecret` + CMK encrypt/decrypt/generate data key; disabled in dev; log group data protection policy. **vLLM** — namespace `inference`, SA `vllm`: read-only S3 on Ohio artifacts bucket + `kms:Decrypt` (no Secrets Manager).

## Part 2 — Official sources

- [EKS clusters regional](https://docs.aws.amazon.com/eks/latest/APIReference/API_Operations.html) — separate Mexico CPU and Ohio GPU clusters.
- [EC2 G6 / L4](https://aws.amazon.com/ec2/instance-types/g6/) — `g6.xlarge`, 1× L4, instance-store NVMe for weight cache.
- [Spot interruption notices](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/spot-instance-termination-notices.html) — 2 minute drain window.
- [vLLM production metrics](https://docs.vllm.ai/en/latest/usage/metrics/) — `vllm:num_requests_waiting`, `vllm:kv_cache_usage_perc`.
- [vLLM serve / shutdown-timeout](https://docs.vllm.ai/en/stable/cli/serve/)
- [KEDA + vLLM (production-stack)](https://docs.vllm.ai/projects/production-stack/en/latest/use_cases/autoscaling-keda.html)

## Part 2 — Node pools and scheduling

Two private EKS clusters (no public API): **Mexico** `platino-<env>-mx` on `agents_<az>` subnets; **Ohio** `platino-<env>-mx-gpu` on `gpu_<az>` (stg/prd only). EKS node groups are regional and must match their cluster.

| Pool | Region | Capacity | Taint | Workloads |
|------|--------|----------|-------|-----------|
| `cpu-system` | Mexico | ON_DEMAND, multi-AZ | none | cluster addons (CNI, metrics agents) |
| `cpu-apps` | Mexico | ON_DEMAND, multi-AZ | none | LLM Gateway, LangGraph, Valkey |
| `gpu-system` | Ohio | ON_DEMAND (small) | none | **KEDA operator**, Prometheus scraper (same cluster as vLLM) |
| `gpu-baseline` | Ohio | ON_DEMAND 1/AZ (prd 2 AZ) | `nvidia.com/gpu=true:NoSchedule` | vLLM baseline Rollouts (`vllm-baseline-a` / `b` prd; one stg) |
| `gpu-burst` | Ohio | SPOT 0–2 | same GPU taint | vLLM burst rollout + **aws-node-termination-handler** (Spot only) |

vLLM pods request `nvidia.com/gpu: 1`, tolerate `nvidia.com/gpu=true:NoSchedule`, and **nodeSelector** `platino.io/node-pool=gpu-baseline` plus `platino.io/zone=a|b` on baseline pods (matching node labels from Terraform). Prd runs **two** Argo Rollouts (`vllm-baseline-a`, `vllm-baseline-b`), each `replicas: 1`; stg runs one baseline in zone `a`. The **NVIDIA device plugin** DaemonSet (GPU taint toleration) advertises `nvidia.com/gpu` on baseline and burst pools. **PodDisruptionBudget (prd only):** `minAvailable: 1` on label `platino.io/pool=gpu-baseline`; stg has no PDB. Gateway and Valkey **nodeSelector** `platino.io/node-pool=cpu-apps` and **topologySpreadConstraints** across Mexico AZs. Dev has no Ohio cluster: CPU **mock** in Mexico namespace `inference`.

Kustomize: [k8s/](../k8s/) (Ohio + Mexico overlays).

## Part 2 — Spot resilience and fast cold starts

The **Server-Sent Events (SSE)** connection from the mobile/web client terminates at the **LLM Gateway in Mexico**; Ohio only sees HTTP requests from the gateway. Spot **burst** nodes run **AWS Node Termination Handler** in **IMDS mode** (`DaemonSet` scheduled only on `gpu-burst` / `spot`) so workers cordon and drain on the ~2 minute interruption notice (managed node groups alone do not guarantee that timing). In-flight vLLM work uses `terminationGracePeriodSeconds: 90`, `preStop` sleep 15s, and `--shutdown-timeout 75`. The internal NLB sets **target deregistration delay 30s** so new gateway connections skip draining pods quickly.

If a stream still fails, the gateway **retries that agent step** on the other zonal ClusterIP Service (`vllm-az-a` or `vllm-az-b`, selecting pods labeled `platino.io/zone=a|b`), not the shared NLB hostname, **without** closing the client SSE.

Model weights (~9 GB FP8) sit on **instance-store NVMe** (`hostPath` `/var/lib/platino/vllm-weights`) via an **init container** that copies from `platino-<env>-model-artifacts-us-east-2` using **EKS Pod Identity** on ServiceAccount **`vllm`** (association in infra 006; **no** instance-profile pull). Runtime still needs Ohio **`eks-pod-identity-agent`** addon, GPU **`ami_type`**, and an NVMe mount launch template (see infra gaps). Warm baselines keep weights on disk across restarts. Full reload after AZ loss ≤15 minutes (Part 1). S3 Express: Phase 2. PDBs do not stop Spot reclaim; HA uses dual baselines + frontier overflow.

## Part 2 — Smart autoscaling

Horizontal scaling for vLLM uses **inference metrics**, not CPU:

| Signal | Source | Scale action |
|--------|--------|----------------|
| Queue depth | `vllm:num_requests_waiting` &gt; 5 (baseline PromQL `app=~"vllm-baseline.*"`) | Scale **burst** rollout up |
| KV pressure | `vllm:kv_cache_usage_perc` &gt; 0.8 | Scale **burst** rollout up |
| Concurrent requests | `vllm:num_requests_running` — saturation signal for SLOs / runbooks; **not** a KEDA trigger (avoids scaling when the batch is full but the queue is empty) | — |
| Low load | Both KEDA triggers below thresholds + cooldown | Burst scale to **zero** |

**KEDA** runs on the **Ohio GPU cluster** (same API server as the burst Rollout). In-cluster Prometheus scrapes baseline `/metrics` via zonal Services; the `ScaledObject` targets only the burst rollout (`minReplicaCount: 0`, `maxReplicaCount: 2`). Mexico does not host a ScaledObject for Ohio workloads. Baseline replicas stay **fixed** (stg: 1, prd: 2)—the **frontier-outage floor**, never scale-to-zero. Campaign runbook may set burst **desired** to 2 but not above Terraform `max=2`.

## Part 2 — Capacity math

| Traffic profile | LLM req/s | SLM req/s (75%) | On-demand `g6.xlarge` | Spot `g6.xlarge` | SLM capacity (approx.) |
|-----------------|-----------|-----------------|----------------------|------------------|-------------------------|
| Normal | 1.2 | 0.9 | 2 (1/AZ) | 0 | ~4 req/s (headroom on 2× L4) |
| Sustained peak | 6 | 4.5 | 2 | **≥1 warm** (max 2) | 2×2.0 + burst ≈ **4.5–8** req/s |
| Burst (~90 s) | 15–20 | 11–15 | 2 | 2 pre-warmed | ~8 req/s on SLM |

For **burst**, demand above ~8 SLM req/s routes to **frontier providers** for the short window; KEDA does not cold-start a new GPU inside 90 seconds. Campaign **pre-scale** sets burst **desired=2** only (Terraform Spot **max** stays 2). Sustained 4.5 SLM req/s assumes **≥1 warm burst** GPU in campaign hours; if Spot is empty, gateway sheds to frontier earlier. KEDA PromQL sums `vllm:num_requests_waiting` on **baseline** pods (always on) while `scaleTargetRef` remains the burst Rollout. Token shape: ~800 input / ~150 output on SLM path.

## Part 2 — Gateway resilience

**LLM Gateway** (namespace `llm-gateway`, ≥2 replicas, PDB) is the only workload with **EKS Pod Identity** read access to Secrets Manager (frontier keys). Request pipeline:

1. **Redact** PAN/PCI patterns before any cache, log, metric, or Ohio hop.
2. **Rate limit** per client/API key.
3. **RBAC-aware semantic cache** — **Valkey** (3 replicas on `cpu-apps`): cache key = model + prompt hash + tool-schema version + **ACL fingerprint** (sorted set of document IDs the caller may read). User A never receives a cache entry built from User B’s restricted corpus.
4. **Route** by policy: simple steps → Ohio **zonal hostnames** in gateway ConfigMap (`VLLM_OHIO_AZ_A` / `_B` → `vllm-az-a`, `vllm-az-b` Services; pods `platino.io/zone=a|b`); shared path via **internal NLB** (**ACM** TLS termination; vLLM **HTTP** on the pod network). Complex steps → primary frontier API. **Circuit breaker** per provider: consecutive **429/5xx** opens the breaker → try secondary frontier → eligible calls fall back to SLM.

vLLM pods use ServiceAccount **`vllm`** with S3 read only (**no** Secrets Manager). Telemetry records latency, status codes, and hashed IDs only (zero PII). Multi-provider routing preserves **99.9%** availability when one frontier API fails, alongside dual Ohio baselines.

## Part 2 — Infra gaps (post-006)

**Closed in [infra/PLANS/006](../infra/PLANS/006-InfraEksNodePoolsAndIdentity.md):** managed node groups, GPU taints, vLLM Pod Identity, internal-ELB subnet tags. **Aligned in [k8s/PLANS/006](../k8s/PLANS/006-K8sInfraContract.md):** nodeSelectors, zonal rollouts, S3 init, device plugin, Spot NTH.

**Still open (infra follow-up):** `eks-pod-identity-agent` addon on Ohio; GPU `ami_type` on node groups; NVMe mount for weights path; AWS Load Balancer Controller IAM. Internal NLB remains a Kubernetes `Service` (not Diagram A).

## Part 3 — CI/CD, GitOps, LLMOps

| Gate | Implementation |
|------|----------------|
| IaC | **Checkov** on every `pull_request` and `push` against [infra/terraform/](../infra/terraform/); no Bridgecrew API key; no external module download. |
| Images | **Trivy** on weekly `promote` only: `${{ vars.ECR_REGISTRY }}/vllm@<digest>` from `gitops/stg-pin.yaml`; HIGH/CRITICAL; fixed vulns required. |
| Data | **dbt** contracts via private **CodeBuild** `platino-dbt-contracts` (non-zero `tag:contract` models); not on public runners. |
| Eval | Monday **13:00 UTC** (07:00 Mexico City): S3 **trigger** with fresh `nonce` → staging golden-set Job → allowlisted summary in `mx-central-1`; thresholds: cases ≥300, JSON ≥98%, faith ≥0.85, **ttft_p95_ms** ≤400 (TTFT per assumption 2). |
| GitOps | Push `master` → `gitops/stg-pin.yaml` (sha, prompt, weights, image digest). Passed eval → `gitops/prd-pin.yaml` + `prd-pin.prev`; failed Rollout analysis → restore prev pin. Shadow-then-canary + auto rollback via Argo Rollouts (Part 2). |
| AWS CI | OIDC on `promote` only; CI role **Deny** `secretsmanager:GetSecretValue`; frontier keys remain gateway Pod Identity only. |

Starter workflow: [`.github/workflows/ai-platform-ci.yml`](.github/workflows/ai-platform-ci.yml) (95 lines); working copy [cicd/ai-platform-ci.yml](../cicd/ai-platform-ci.yml).

## Part 3 — Official sources

- [Checkov GitHub Action](https://github.com/bridgecrewio/checkov-action)
- [Trivy Action](https://github.com/aquasecurity/trivy-action)
- [dbt model contracts](https://docs.getdbt.com/docs/mesh/govern/model-contracts)
- [GitHub OIDC on AWS](https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-aws)
- [Argo Rollouts canary / analysis](https://argo-rollouts.readthedocs.io/en/stable/features/canary/)

## Part 4 — Official sources

- [OpenTelemetry trace context](https://www.w3.org/TR/trace-context/) — `traceparent` / `tracestate` propagation.
- [AWS Distro for OpenTelemetry](https://aws-otel.github.io/docs) — collector pipelines in `mx-central-1`.
- [CloudWatch Logs data protection](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/monitor-log-data-patterns.html) — audit evidence.
- [Kubernetes NetworkPolicy](https://kubernetes.io/docs/concepts/services-networking/network-policies/) — gateway-only Ohio egress (enforced via Mexico EKS vpc-cni `ENABLE_NETWORK_POLICY` in Terraform).

## Part 4 — End-to-end tracing

After **PAN redact**, the LLM Gateway starts the root span `gateway.request` and propagates **W3C `traceparent` only** (no baggage or custom headers with user text) on Ohio TLS :8000. Child spans: `langgraph.step`, `vector.query` (hashed doc ids, latency), `llm.vllm` (client, zonal Ohio hostname), `llm.frontier` (client), `erp.call`. Ohio vLLM does not emit server spans in Phase 1; `--disable-log-requests` on baseline/burst rollouts.

Gateway pods export OTLP to the Mexico ADOT collector ([`k8s/mexico/observability/`](k8s/mexico/observability/)) via `OTEL_EXPORTER_OTLP_ENDPOINT`. ADOT applies an attribute allowlist (drops prompt/completion/PAN/tool args), sends **traces to AWS X-Ray** in `mx-central-1` (Pod Identity on `adot-collector`), and app metrics to **CloudWatch**. Ohio keeps **metrics-only** ADOT with a `vllm:*` label filter; spans never land in `us-east-2`.

**Compliance (LFPDPPP / PCI):** Customer-adjacent telemetry is stored only in `mx-central-1`. PAN is stripped at the gateway before cache, logs, traces, metrics, or the Ohio hop, so PCI scope stays on the Mexico gateway/data path; Ohio GPU VPC remains outside CDE. Personal data is not persisted in Ohio telemetry (numeric vLLM metrics only, request logging disabled).

## Part 4 — PII redaction and audit proof

| Layer | Control |
|-------|---------|
| Application | Gateway `PAN_REDACT`; no prompt/completion in structured logs |
| Collector | ADOT transform allowlist; traces → X-Ray (`mx-central-1`); app metrics → CloudWatch |
| Infrastructure | Rotation Lambda log data protection ([Part 1](../infra/terraform/modules/platform/secrets.tf)); quarterly **negative regex** on Mexico log groups and **X-Ray trace sample** in `mx-central-1` (allowlist keys only) |

## Part 4 — SLIs, SLOs, and alerting

Business window: Mon–Sat 08:00–22:00 `America/Mexico_City`. **Page** (`severity: page`) → Alertmanager → SNS topic [`sre_page_sns_topic_arn`](../infra/terraform/modules/platform/observability_sre.tf) in `mx-central-1`. **Ticket** (`severity: ticket`) → Alertmanager email receiver (`platform-ticket@platino.local`).

| Domain | SLI | SLO | Page | Ticket |
|--------|-----|-----|------|--------|
| Pipelines | `platino_pipeline_lag_seconds` | 99% of 15m windows ≤15m | lag >30m / 10m | lag 15–30m / 15m |
| Retrieval | `platino_vector_query_success_ratio` | 99.9% / 30d | success <90% / 5m | P95 latency >800ms / 15m |
| GPU inference | Baseline TTFT P95 | ≤400ms (business window) | TTFT >400ms / 5m; queue >5 @ burst=max | KV >0.8 / 10m |
| Agents | Gateway HTTP success | 99.9% / 30d; P95 E2E <3.5s, TTFT <1.2s | 5xx >2% / 5m | TTFT P95 >1.2s / 15m |

Rules: [`k8s/mexico/observability/prom-rules-platform.yaml`](../k8s/mexico/observability/prom-rules-platform.yaml), [`k8s/ohio/observability/prom-rules-gpu.yaml`](../k8s/ohio/observability/prom-rules-gpu.yaml), loaded by in-cluster Prometheus and routed via Alertmanager (`page` → SNS, `ticket` → email). Pipeline/vector gauges use placeholder textfile metrics until dbt/vector exporters ship.

## Part 4 — Incident runbooks

- [GPU OOM or queue saturation](../sre/runbooks/gpu-oom-queue.md)
- [Primary frontier provider outage](../sre/runbooks/frontier-provider-outage.md)

## Part 4 — Recovery (RPO / RTO)

| Scenario | RPO | RTO |
|----------|-----|-----|
| Single-AZ, Mexico gateway | 0 | &lt;5 min |
| Single-AZ, Ohio GPU (prd) | 0 while other AZ baseline serves | &lt;15 min full capacity (stg single node &lt;30 min) |
| Single-AZ, Valkey (cache) | cache miss | &lt;15 min |
| Logical corruption, git/config | 0 | &lt;30 min |
| Logical corruption, model weights (S3 version + CRR) | minutes (async replica) | &lt;60 min |
| Logical corruption, vector + warehouse | 15 min (contract) | &lt;4 h (+ reindex &lt;30 min; backups follow-up) |

**Ohio path defense:** Terraform adds **no** peering route on `agents` subnets (only **`gateway_<az>`** may reach Ohio). **NetworkPolicy** default-deny egress in `llm-gateway` plus gateway-only :8000 to GPU CIDR ([`network-default-deny.yaml`](../k8s/mexico/base/network-default-deny.yaml), [`network-gateway-egress.yaml`](../k8s/mexico/base/network-gateway-egress.yaml)), enforced by Mexico EKS **vpc-cni** addon `ENABLE_NETWORK_POLICY=true` ([`observability_sre.tf`](../infra/terraform/modules/platform/observability_sre.tf)). LangGraph stays in `llm-gateway` and must call the gateway (no direct vLLM).

**Multi-region:** Out of scope; Ohio is a GPU extension of Mexico.

## Part 5 — Official sources

- [EC2 G6 / NVIDIA L4](https://aws.amazon.com/ec2/instance-types/g6/) — `g6.xlarge` baseline inference.
- [EC2 G5 / A10G](https://aws.amazon.com/ec2/instance-types/g5/) — rejected vs L4 $/TTFT for FP8 8B.
- [EC2 G6e / L40S](https://aws.amazon.com/ec2/instance-types/g6e/) — rejected vs dual-L4 HA floor cost.
- [vLLM quantization](https://docs.vllm.ai/) — FP8 serve path; continuous batching default.
- [AWS Spot best practices](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/spot-best-practices.html) — burst only, not HA floor.
- [AWS Billing tags](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/cost-alloc-tags.html) — `BusinessUnit` / `UseCase` dictionary.
- Full monthly table: [FinOpsCostBreakdownTable.md](FinOpsCostBreakdownTable.md).

## Part 5 — GPU and compute optimization

**Hardware:** Production inference runs on **`g6.xlarge`** (one **NVIDIA L4**, 24 GB) in **`us-east-2`**. **A10G** (`g5.xlarge`, ~$1.006/hr Ohio) costs more per hour without matching the shipped FP8 8B artifact. **L40S** (`g6e.xlarge`, ~$1.861/hr) cannot replace **two AZ-pinned on-demand baselines** without blowing the GPU slice (~$1,175/mo for two L4s vs ~$2,700+ for two L40S).

**Quantization:** **FP8** (~9 GB VRAM) is live on Ohio baseline rollouts (`--quantization fp8` in prd/stg overlays) and `8b-fp8` images on burst. **INT4** is deferred to Phase 2 until a new golden-set eval passes (faithfulness gate is tied to FP8 weights).

**Continuous batching:** vLLM batches concurrent prefills/decodes by default—the basis for **~2.0 SLM req/s per L4** at P95 TTFT &lt; 400 ms. Normal traffic (**0.9 SLM req/s**) fits two warm on-demand GPUs without a third always-on node.

**Spot vs on-demand:** **`gpu_baseline_a` / `gpu_baseline_b`** stay **on-demand** `min=max=1` per AZ (frontier-outage floor). **`gpu_burst`** is **Spot** `min=0`, `max=2` with Node Termination Handler—campaign capacity, **not** the 99.9% floor.

**Dev/stg off-hours:** Dev has **no GPU VPC** and **no Network Firewall endpoints** (synthetic/test data only; egress via NAT). The FinOps table prices dev/stg Mexico CPU, NAT, staging `g6.xlarge`, and staging Ohio `gpu-system` at **50%** uptime (Mon–Sat 08:00–22:00 `America/Mexico_City`). **Production** keeps per-AZ Network Firewall inspection. EKS control planes and prd baselines are **24×7**. Terraform `desired_size` mins are still weekly until a scheduler is added.

**Cost-allocation tags:** Resources inherit `Environment`, `Platform`, and `CostCenter=ai-platform` from Terraform. Chargeback adds **`BusinessUnit`** (`stores`, `ecommerce`, `credit`, `platform`) and **`UseCase`** (`slm-inference`, `agent-gateway`, `data-pipeline`, `rag`, `observability`, `shared-network`). Ohio GPU carries **`platform` / `slm-inference`** only; **`credit`** stays on Mexico gateway and data tiers (PAN never on GPU accounts).

## Part 5 — Architecture decision record

**ADR:** Self-hosted Kubernetes **vLLM** *vs.* managed / low-cost **frontier APIs**.

| | |
|---|---|
| **Decision** | Self-host the **8B FP8** SLM for ~**75%** of calls (~800 in / ~150 out). Route complex steps, **429/5xx**, and demand above **~8 SLM req/s** to frontier providers. |
| **Alternative A** | 100% frontier APIs — preserves quality flexibility but retains **~$31k/mo** spend. |
| **Alternative B** | 100% self-host — violates burst and frontier-quality needs for a team that does **not** train models. |
| **Consequences** | ~**$1,175/mo** for two warm L4s; platform ops owned by the 5-person team; FP8 locked to eval artifacts; Spot **cannot** substitute for on-demand baselines. |

## Part 5 — Phasing (90 days vs later)

**Phase 1 (first 90 days):** Ship the locked GPU mix (dual prd on-demand L4 + Spot burst), FP8 weights, continuous batching, dev/stg **operating-hours** cost model, **prd-only Network Firewall**, and the tag dictionary for CUR. Run **in-cluster Prometheus** and **CloudWatch** OTLP traces (no AMP). Book **0%** semantic cache on frontier API spend; defer **Compute Savings Plans** until one month of GPU utilization is measured. **Booked all-in ~$11,927.97/mo** — within the **$10k–$12k** band.

**Phase 2:** Measure Valkey **full-hit** rate, then book it (~**7%** of the $7,750 frontier line closes the cap toward **~$11,730**). Add Savings Plans on baselines, S3 Express sync, AMP/Grafana, larger RDS/pgvector if `db.t4g.medium` is tight, and INT4 only after eval. No third always-on GPU; no Spot HA floor. Multi-region DR stays a one-line out-of-scope note.