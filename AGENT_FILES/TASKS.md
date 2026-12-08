# Tasks

## Main goal

**Section 6 — Final deliverables checklist** (complete all before submission):

- [ ] **1. Architecture document (5–8 pages):** Markdown or PDF covering section 5 Parts 1–5. Working copy: [DELIVERABLES/Architecture Document.md](../DELIVERABLES/Architecture%20Document.md).
- [ ] **2. Two architecture diagrams:**
  - [ ] *Diagram A:* Cloud, VPC, private subnets, VPC endpoints, and egress security topology — [DELIVERABLES/Diagram A-Infra.md](../DELIVERABLES/Diagram%20A-Infra.md).
  - [x] *Diagram B:* Kubernetes cluster layout, CPU/GPU node pools, vLLM, and LLM Gateway flow — [DELIVERABLES/Diagram B-Kubernetes.md](../DELIVERABLES/Diagram%20B-Kubernetes.md).
- [ ] **3. Three starter code/config files** (max 100 lines each, must pass static validation):
  - [ ] [DELIVERABLES/infra/main.tf](../DELIVERABLES/infra/main.tf) (working Terraform lives under [infra/terraform/](../infra/terraform/)).
  - [x] [DELIVERABLES/k8s/vllm-rollout.yaml](../DELIVERABLES/k8s/vllm-rollout.yaml)
  - [x] [DELIVERABLES/.github/workflows/ai-platform-ci.yml](../DELIVERABLES/.github/workflows/ai-platform-ci.yml)
- [x] **4. FinOps cost breakdown table:** Itemized monthly estimate (GPU, CPU, data, observability, remaining frontier LLM calls), explicit assumptions, and **cost per 1,000 calls** vs **$10k–$12k/month** target — [DELIVERABLES/FinOpsCostBreakdownTable.md](../DELIVERABLES/FinOpsCostBreakdownTable.md).
- [x] **5. AI tool usage note:** How AI tools assisted the work and what suggestions were modified or rejected — [DELIVERABLES/AIToolUsageNote.md](../DELIVERABLES/AIToolUsageNote.md) (§6 item 5; all architecture parts + deliverables).

## Sub-tasks (section 5 — architecture rubric)

Each part: **Grok 4.7** reads `almacenes-de-platino-devops-case-study.md`, `AGENT_FILES/MEMORY.md`, and `.cursor/rules/`, then writes the next plan under `AGENT_FILES/PLANS/` (`NNN-PascalCaseName.md`). **Composer 2.5** executes that plan. Do not implement the part until the plan exists.

- [x] **Part 1: Infrastructure-as-Code, Private Networking & Zero-Trust (25%)** — Grok 4.7: create plan → Composer 2.5: execute plan. Plan: [infra/PLANS/001-InfraSetUp.md](../infra/PLANS/001-InfraSetUp.md).
- [x] **Part 2: Kubernetes, GPU Serving (vLLM) & LLM Gateway (25%)** — Plans: [k8s/PLANS/005-K8sGpuGateway.md](../k8s/PLANS/005-K8sGpuGateway.md), [006-K8sInfraContract.md](../k8s/PLANS/006-K8sInfraContract.md); manifests [k8s/](../k8s/).
- [x] **Part 3: CI/CD, GitOps & LLMOps (20%)** — [006-CicdRound2Gate.md](../cicd/plans/006-CicdRound2Gate.md); [005-CicdGitOpsLlmops.md](../cicd/plans/005-CicdGitOpsLlmops.md); gate R2 **APPROVED**.
- [x] **Part 4: Observability, SRE & Disaster Recovery (15%)** — Plan: [sre/PLANS/006-SreObservabilityDr.md](../sre/PLANS/006-SreObservabilityDr.md); gate [sre/DesignValidation.md](../sre/DesignValidation.md) Rounds 1–2 REJECTED, Round 3 APPROVED (parent).
- [x] **Part 5: FinOps & Architecture Decision Record (15%)** — Plan: [finOps/PLANS/007-FinOpsAdr.md](../finOps/PLANS/007-FinOpsAdr.md); gate R2 **APPROVED** — [finOps/DesignValidation.md](../finOps/DesignValidation.md).

## Completed

- [x] Initial scaffold (plan `AGENT_FILES/PLANS/000-InitialPlan.md`): agent files, rules, repository setup.