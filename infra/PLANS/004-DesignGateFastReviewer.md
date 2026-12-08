
**Operator request:** Use **`grok-4.7-high-fast`** for the gate subagent; avoid long runs and invisible web fetches.

## 1. Document the gate contract (small doc edits)

Update **only** forward-looking text (leave historical Round 1/2 headers unchanged):

| File | Change |
|------|--------|
| [001-InfraSetUp.md](001-InfraSetUp.md) | Replace `grok-4.7-high` with **`grok-4.7-high-fast`** in the Design gate line and execution step 4. Add a **Reviewer invocation** bullet block: `subagent_type: generalPurpose`, `model: grok-4.7-high-fast`; **forbidden:** `WebFetch`, `WebSearch`, `browser_*`, opening URLs from Official sources; **allowed:** `Read` (and `Write` append to `DesignValidation.md` only). Input files are exactly: `AGENTS.md`, `.cursor/rules/non-negotiable-platform.mdc`, `001-InfraSetUp.md`, `DesignValidation.md` (superseded rounds). |
| [003-InfraRound3Gate.md](003-InfraRound3Gate.md) | Same model slug + invocation block under **Single-reviewer gate** (historical note: Round 3 was first attempted with `grok-4.7-high`). |
| [MEMORY.md](../../AGENT_FILES/MEMORY.md) | Under **Decisions & constraints:** design gate = **one** `grok-4.7-high-fast` reviewer, **local files only**, verdict appended to `infra/DesignValidation.md`. |

Do **not** edit Cursor `.cursor/plans/*.plan.md` files.

## 2. Run Round 3 (Composer executes)

Launch **one** `Task` with:

```text
model: grok-4.7-high-fast
subagent_type: generalPurpose
```

**Prompt essentials** (copy into Task `prompt`):

- Read the four local paths above; do not use network or browser tools.
- Apply the Round 3 checklist in 001 step 4.
- Append `## Round 3 — Reviewer (grok-4.7-high-fast)` to [DesignValidation.md](../DesignValidation.md): criticism bullets only; final line `Verdict: APPROVED` or `Verdict: REJECTED`.
- Return only the verdict line to the parent agent.

If the subagent is backgrounded or exceeds ~3 minutes without appending Round 3, **parent agent** performs the same append locally (same section title and rules) so the gate does not block on subagent infra — document in [HANDOFF.md](../../AGENT_FILES/HANDOFF.md) which path was used.

## 3. After verdict

```mermaid
flowchart LR
  verdict{Round3Verdict}
  verdict -->|APPROVED| steps6to11[001_steps_6_to_11]
  verdict -->|REJECTED| handoffStop[HANDOFF_stop]
```

**If `Verdict: REJECTED`:** Update [HANDOFF.md](../../AGENT_FILES/HANDOFF.md) with bullets; **stop** (no Terraform). Mark plan todos complete.

**If `Verdict: APPROVED`:** Execute unchanged [001](001-InfraSetUp.md) steps 6–11:

- Terraform tree under `infra/terraform/` per module list in 001.
- Fill [DELIVERABLES/Diagram A-Infra.md](DELIVERABLES/Diagram%20A-Infra.md), official sources + Suggestion 1 in [Architecture Document.md](DELIVERABLES/Architecture%20Document.md).
- [MEMORY.md](../../AGENT_FILES/MEMORY.md) Part 1 facts after validate.
- `terraform fmt` + `validate` per env (`init -backend=false`); **no apply**.
- FinOps Ohio ~$2.6k–$2.7k/mo in [FinOpsCostBreakdownTable.md](DELIVERABLES/FinOpsCostBreakdownTable.md).
- HANDOFF + Part 1 checkbox in [TASKS.md](AGENT_FILES/TASKS.md) only after validate passes.

## 4. Plan file for this pass

Create [004-DesignGateFastReviewer.md](004-DesignGateFastReviewer.md) with this body (markdown only) so execution is traceable without touching Cursor plan files.

## Out of scope

Rewriting 002 history, changing design content in 001 unless Round 3 rejects and lists new gaps, `terraform apply`, commits unless José asks.
