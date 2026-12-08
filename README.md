# Almacenes de Platino — Senior DevOps / Platform Engineer (Data & AI) Case Study

> **TL;DR (What this document is about):**  
> You are designing the cloud, Kubernetes, security, CI/CD, observability, and cost-optimization foundation for **Almacenes de Platino**, an omnichannel Mexican retailer. Your mission is to move a 5-person Data & AI team out of a risky, single-account AWS setup into a secure, automated, 99.9%-available platform—while **cutting monthly AI/infrastructure spend by ~65% (from ~$31,000 to $10,000–$12,000/month)**.

---

## 1. Company & Team Snapshot

| Aspect | Current Situation & Context |
| :--- | :--- |
| **Company** | **Almacenes de Platino** — Omnichannel retailer in Mexico (25 physical stores, e-commerce site, mobile app, and proprietary credit card). |
| **Your Role** | **Senior DevOps / Platform Engineer (Data & AI)** — You own infrastructure, deployments, security, observability, and FinOps. You do **not** train or design ML models. |
| **Team Size** | **5 people total** (2 Data Engineers + 2 AI/ML Engineers + You). *Crucial constraint:* Everything you propose must be realistic for a 5-person team to operate. Prefer managed services and defer nice-to-haves to Phase 2. |
| **Current Pain Points** | Single AWS account mixing test & prod data, unstandardized EKS cluster, manual scripts/notebooks, shared static credentials, and zero automated deployment pipelines. |
| **Cloud Preference** | **AWS** (preferred), though GCP or Azure is acceptable if strongly justified. |

---

## 2. The 5 Core Workloads & Their Biggest Risks

Your platform must reliably run five distinct systems:

1. **Data Pipelines (`dbt` + CDC Ingestion)**
   * **What it does:** Pulls Point-of-Sale (POS) and ERP data every 15 minutes (overnight batch + continuous incremental loads; jumps **4x** during sales campaigns).
   * **Main Risk:** If lag exceeds **15 minutes**, AI agents give customers outdated inventory answers.

2. **RAG Search & Context Engine**
   * **What it does:** Vector database + metadata search with Role-Based Access Control (RBAC) across product catalogs and internal PDFs. Supports concurrent queries plus incremental re-indexing in **< 30 minutes**.
   * **Main Risk:** Search outages or permission leaks exposing restricted internal documents to the wrong user roles.

3. **Agent Orchestrator (`LangGraph`)**
   * **What it does:** Python services managing multi-step AI agent state, calling ERP/ITSM APIs, and streaming responses over Server-Sent Events (SSE).
   * **Main Risk:** Infinite agent loops, slow ERP timeouts, or prompt-injection/tool-calling abuse.

4. **Self-Hosted Small Language Model (SLM)**
   * **What it does:** Runs an **8B-parameter open model** via **vLLM** on GPUs (target **P95 latency < 400 ms**).
   * **Main Risk:** Paying for idle GPUs, GPU Out-Of-Memory (OOM) crashes, and slow cold starts during traffic spikes.

5. **LLM Gateway**
   * **What it does:** Central proxy routing traffic between expensive frontier models and your self-hosted 8B SLM, handling fallbacks and caching. Target interactive latency: **P95 < 3.5 s** and **Time-To-First-Token (TTFT) < 1.2 s**.
   * **Main Risk:** Rate limits (`HTTP 429`), external provider outages, and runaway API token bills.

---

## 3. Traffic Numbers & Cost-Reduction Math

### Traffic Profile
* **Monthly Volume:** ~450,000 agent flows/month (~2,000,000 total LLM calls/month, averaging ~4.5 steps per flow).
* **Normal Hours:** ~80% of traffic happens **Monday–Saturday, 08:00–22:00** (~1.2 requests/sec average).
* **Peak Campaigns (Paydays, Hot Sale, Buen Fin):**
  * **Sustained peak:** ~6 requests/sec.
  * **Short bursts:** 15–20 requests/sec lasting ~90 seconds.

### The Cost Challenge (~65% Savings Target)
* **Current Spend:** **~$31,000/month** (100% frontier models, ~3,500 input / ~350 output tokens per call, no prompt caching).
* **Target Spend:** **$10,000–$12,000/month** (a **60%–68% reduction**) covering *everything*: GPUs, CPU nodes, LLM Gateway, observability, data services, and remaining frontier API calls.
* **Key Lever:** **65%–75%** of calls (~800 input / ~150 output tokens) are simple enough to offload to your self-hosted **8B SLM**:
  * FP16 footprint: ~16 GB VRAM
  * FP8 footprint: ~9 GB VRAM
  * 4-bit quantized footprint: ~5–6 GB VRAM

---

## 4. Non-Negotiable Security, Compliance & Reliability Rules

* **Zero Static Secrets:** Use workload identity (EKS Pod Identity). Secrets must live in a Secrets Manager with automatic rotation, accessible **only** by the LLM Gateway.
* **Zero Public Exposure:** Databases, vector indexes, and vLLM inference endpoints must live in isolated private subnets with no public IPs.
* **Zero PII in Telemetry:** No Personally Identifiable Information in logs, traces, or metrics.
* **Compliance:** Must satisfy **LFPDPPP** (Mexican data privacy law) and **PCI-DSS** (proprietary credit card context), including a clear justification for the chosen cloud region.
* **High Availability:** **99.9% uptime**, surviving single Availability Zone (AZ) failures and external LLM provider outages. *(Multi-region Disaster Recovery is out of scope beyond a brief note.)*
* **Safe Weekly Releases:** Frequent weekly updates gated by automated quality, safety, and auditability checks.

---

## 5. Required Architecture Sections (Evaluation Rubric)

Your written architecture document must address these five areas (weighted by importance):

### Part 1: Infrastructure-as-Code, Private Networking & Zero-Trust (25%)
* **Environment Isolation:** Separate Dev, Staging, and Prod environments (accounts/projects) with remote Terraform/OpenTofu state, state locking, drift detection, and clean promotion workflows.
* **Network Topology:** VPC design with isolated subnets for data and GPU nodes, plus VPC Endpoints / PrivateLink so traffic never traverses the public internet.
* **Egress Controls:** Strict outbound filtering to block data exfiltration if an agent is tricked by prompt injection.
* **Identity & Encryption:** Pod Identity, automated secret rotation, and KMS encryption at rest/in transit.

### Part 2: Kubernetes, GPU Serving (vLLM) & LLM Gateway (25%)
* **Node Pools & Scheduling:** Dedicated CPU vs. GPU node pools using taints, tolerations, and Pod Disruption Budgets (PDBs).
* **Spot Resilience & Fast Cold Starts:** Graceful Spot instance draining without dropping active SSE streams, plus fast model weight loading (e.g., local NVMe cache / S3 Express / pre-baked images).
* **Smart Autoscaling:** Scale vLLM pods using **inference metrics** (queue depth, KV-cache utilization, concurrent requests) rather than CPU %, balancing warm replicas against scale-to-zero rules.
* **Capacity Math:** Show exact GPU/replica counts for **normal (1.2 req/s)**, **sustained peak (6 req/s)**, and **burst (15–20 req/s)** loads.
* **Gateway Resilience:** Multi-provider routing, rate limiting, circuit breakers, `429`/`5xx` fallbacks, and **RBAC-aware semantic/prompt caching** (ensuring User A never receives cached answers derived from User B's restricted documents).

### Part 3: CI/CD, GitOps & LLMOps (20%)
* **Security & Data Gates:** Static IaC scanning (Checkov/tfsec), container vulnerability scanning (Trivy), and `dbt` / data contract tests.
* **Blocking Eval Gate:** Before promoting prompt, graph, or model-weight changes, run an automated evaluation against a **~300-case golden dataset** with hard thresholds:
  * Valid JSON output **>= 98%**
  * Chosen quality / faithfulness score threshold
  * Inference latency **P95 <= 400 ms**
* **Traceability & Progressive Delivery:** Versioned artifacts linking code + prompts + model weights, deployed via **Shadow -> Canary** rollouts with automated rollback.

### Part 4: Observability, SRE & Disaster Recovery (15%)
* **End-to-End Tracing:** OpenTelemetry traces spanning `LLM Gateway -> LangGraph -> Vector Index -> vLLM / Frontier LLM -> ERP`.
* **PII Redaction:** Define *where* PII is scrubbed before telemetry storage and how you prove compliance during audits.
* **SLIs, SLOs & Alerting:** Define **4 SLIs/SLOs** (pipelines, retrieval, GPU inference, agents) and distinguish urgent **page** alerts from **ticket/warning** alerts.
* **Incident Runbooks:** Write initial operational runbooks for **any 2 of these 3 failure modes**:
  1. GPU OOM or queue saturation
  2. Primary frontier LLM provider outage
  3. Data pipeline lag > 30 minutes
* **Recovery Table:** RPO / RTO targets for both a **single-AZ outage** and **logical data corruption**.

### Part 5: FinOps & Architecture Decision Record (15%)
* **GPU & Compute Optimization:** Justify GPU hardware (e.g., NVIDIA L4, A10G, or L40S), quantization (FP8/INT4), continuous batching, Spot vs. On-Demand mix, off-hours shutdown for Dev/Staging, and cost-allocation tags by business unit/use case.
* **1 Short ADR:** Pick **one** major trade-off and document the decision, alternatives, and consequences:
  * Self-hosted Kubernetes vLLM *vs.* managed/low-cost frontier APIs
  * Centralized LLM Gateway *vs.* direct SDK calls from services
  * Monorepo + GitOps (ArgoCD) *vs.* per-repository CI/CD pipelines
* **Phasing Note (5–8 lines):** Clearly separate **Phase 1 (First 90 Days)** essentials from **Phase 2 (Later)** enhancements.

---

## 6. Final Deliverables Checklist

Before submitting, verify that your package includes all **5 required items**:

- [ ] **1. Architecture Document (5–8 pages):** Clean Markdown or PDF covering Parts 1–5 above.
- [ ] **2. Two Architecture Diagrams:**
  - *Diagram A:* Cloud, VPC, private subnets, VPC endpoints, and egress security topology.
  - *Diagram B:* Kubernetes cluster layout, CPU/GPU node pools, vLLM, and LLM Gateway flow.
- [ ] **3. Three Starter Code/Config Files (max 100 lines each, must pass static validation):**
  - `infra/main.tf` (or Pulumi equivalent)
  - `k8s/vllm-rollout.yaml`
  - `.github/workflows/ai-platform-ci.yml` (or GitLab CI equivalent)
- [ ] **4. FinOps Cost Breakdown Table:** Itemized monthly estimate (GPU, CPU, data, observability, remaining frontier LLM calls), explicit assumptions, and **cost per 1,000 calls** compared against the **$10k–$12k/month** target.
- [ ] **5. AI Tool Usage Note:** A brief closing note explaining how AI tools assisted your work and what suggestions you modified or rejected.
