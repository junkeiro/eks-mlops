# Project: Almacenes de Platino — EKS MLOps case study

> Deliver the section 6 submission package for the Senior DevOps / Platform Engineer (Data & AI) case study by completing the five section 5 architecture parts.

## Context files (read at session start)

**Detect first** — read whatever exists from:

- **MEMORY.md** — `AGENT_FILES/MEMORY.md` (company, workloads, traffic/cost context; repository decisions)
- **TASKS.md** — `AGENT_FILES/TASKS.md` (section 6 deliverables; section 5 parts as sub-tasks)
- **HANDOFF.md** — `AGENT_FILES/HANDOFF.md`
- **Case study** — `almacenes-de-platino-devops-case-study.md` (full rubric)
- **Repository rules** — `.cursor/rules/` (non-negotiable security, compliance, reliability)
- **Plans** — `AGENT_FILES/PLANS/` for cross-cutting parts; **Part 1 infra plans** live in `infra/PLANS/` (`001-InfraSetUp.md`, etc.)
- **Deliverables** — `DELIVERABLES/` (section 6 submission files; diagrams and graded starters)
- **Infra worktree** — `infra/` (Terraform under `infra/terraform/`; plans under `infra/PLANS/`; design gate in `infra/DesignValidation.md`)

No Jira tracking for this project.

## Planning vs execution

| Role | Responsibility |
|------|----------------|
| **Grok 4.7** | Read context and **write** the next plan file under `AGENT_FILES/PLANS/`. Do **not** implement architecture or deliverables in a planning-only session. |
| **Composer 2.5** | **Execute** the approved plan (files, configs, commits when explicitly requested in that plan). |

Before implementing a section 5 part, a plan for that part must exist (`AGENT_FILES/PLANS/` or `infra/PLANS/` for Part 1 infrastructure). Use the next sequential three-digit prefix and a PascalCase logical name.

## Behaviour

- Always read the context files above **from their actual paths** before starting work.
- Treat section 4 constraints as mandatory via `.cursor/rules/non-negotiable-platform.mdc`.
- Update **AGENT_FILES/TASKS.md** as deliverables and parts progress; update **HANDOFF.md** at the end of working sessions.
- Update **AGENT_FILES/MEMORY.md** only for decisions, constraints, or discoveries worth preserving — not routine progress.
- Do **not** create `AGENT_FILES/JIRA/` unless the operator explicitly asks.