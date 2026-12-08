# Case study agent scaffold

Case study stays the source document at [almacenes-de-platino-devops-case-study.md](../../almacenes-de-platino-devops-case-study.md). No Jira files. No `git init` or `git remote add`.

Verified git state: `.git` exists; branch `master` has no commits yet; `origin` is `https://github.com/junkeiro/eks-mlops.git` (fetch and push). `git ls-remote --symref origin HEAD` returned no refs. Untracked now: `README.md`, `almacenes-de-platino-devops-case-study.md`.

## Who writes vs who runs

- **Grok 4.7** creates plans only. It does not implement them.
- **Composer 2.5** executes those plans (files, and for this plan the commit and push).
- This document is plan `000`. Execution of this plan is Composer 2.5’s job.
- Plan files live in [AGENT_FILES/PLANS/](.). Name: three digits, hyphen, logical name in PascalCase with words joined. This file: `000-InitialPlan.md`. The next plan is `001-...md`.

```mermaid
flowchart TD
  grok[Grok47_writes_plan]
  composer[Composer25_executes]
  grok --> planFile[AGENT_FILES_PLANS_000_InitialPlan]
  planFile --> composer
  composer --> agents[AGENTS_md]
  composer --> memoryFile[MEMORY_s1_to_s3]
  composer --> rulesFile[cursor_rule_s4]
  composer --> tasksFile[TASKS_s5_parts]
  tasksFile --> section6[Section6_deliverables]
  composer --> push[commit_and_push_origin]
```

## Files Composer 2.5 creates

- [AGENT_FILES/PLANS/000-InitialPlan.md](000-InitialPlan.md) — this plan, markdown body only (no Cursor frontmatter).

- [AGENTS.md](../../AGENTS.md) — goal is the section 6 package via the five section 5 parts. Read `AGENT_FILES/` (MEMORY, HANDOFF, TASKS) and `.cursor/rules/` before work. Plans go in `AGENT_FILES/PLANS/` using `NNN-PascalCaseName.md`. Grok 4.7 writes the plan; Composer 2.5 executes it; do not implement a part in the planning session. No Jira.

- [AGENT_FILES/MEMORY.md](../MEMORY.md) — sections 1–3 copied from the case study (keep the numbers):
  - Section 1: company, role (no model training), 5-person team, pain points, AWS preference.
  - Section 2: five workloads and their main risks.
  - Section 3: traffic profile and the ~65% cost target, including token sizes and VRAM footprints.
  - Decisions: no Jira. Git repo on `master`, remote `origin` = `https://github.com/junkeiro/eks-mlops.git`. Model split: Grok 4.7 plans, Composer 2.5 executes. `AGENT_FILES/` holds memory, tasks, and `PLANS/`.

- [AGENT_FILES/HANDOFF.md](../HANDOFF.md) — empty starter (`Latest session` / `Previous sessions`).

- [AGENT_FILES/TASKS.md](../TASKS.md) — single file. **Main goal** is section 6, as checkboxes:
  - Architecture document (5–8 pages) covering parts 1–5
  - Diagram A (cloud/VPC/endpoints/egress) and Diagram B (cluster, CPU/GPU pools, vLLM, gateway)
  - `infra/main.tf`, `k8s/vllm-rollout.yaml`, `.github/workflows/ai-platform-ci.yml` (max 100 lines each, static validation)
  - FinOps table vs the $10k–$12k/month target, including cost per 1,000 calls
  - AI tool usage note
- **Sub-tasks** are the five section 5 parts only (weights kept in the headings). Each part has exactly one action:
  - Grok 4.7 reads the case study, `AGENT_FILES/MEMORY.md`, and repository rules, then writes the next `AGENT_FILES/PLANS/NNN-PascalCaseName.md`. Composer 2.5 executes that plan. Do not design the part in this scaffold.
- No further breakdown of IaC, GPU math, CI, SLOs, or the ADR.

- [.cursor/rules/non-negotiable-platform.mdc](../../.cursor/rules/non-negotiable-platform.mdc) — section 4 only, `alwaysApply: true`:
  - Zero static secrets (Pod Identity; secrets manager with rotation; LLM Gateway only)
  - Zero public exposure (private subnets, no public IPs on data stores, vector indexes, vLLM)
  - Zero PII in telemetry
  - LFPDPPP and PCI-DSS, with a region justification
  - 99.9% uptime, single-AZ survival, external LLM outage survival; multi-region DR is a brief note only
  - Safe weekly releases with automated quality, safety, and auditability gates

## Commit and push (end of execution)

Composer 2.5, after the files above exist:

- Stage the new scaffold plus the already untracked `README.md` and `almacenes-de-platino-devops-case-study.md`. Do not stage secrets.
- One commit, Conventional Commits, subject line only (no scope, no body). Example subject: `chore: scaffold case study agent files`.
- `git push -u origin HEAD` to `origin` (`https://github.com/junkeiro/eks-mlops.git`). Default branch stays **`master`** (operator confirmed). Remote had no refs when checked; this is the first push.

## Out of scope for this pass

- Architecture document, diagrams, Terraform/Kubernetes/CI files, FinOps numbers, or per-part designs.
- `PR.md`, `AGENT_FILES/JIRA/`, `.gitignore` changes. `AGENT_FILES/` stays trackable and is included in the commit.