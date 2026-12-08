# 006 CI/CD Round 2 gate — execute after Round 1 REJECTED

Round 1: **`Verdict: REJECTED`** in [DesignValidation.md](../DesignValidation.md).

**Amended design:** [005-CicdGitOpsLlmops.md](005-CicdGitOpsLlmops.md) (identity table, rubric, workflow block updated per Round 1 bullets).

## Execution (Composer)

1. Confirm 005 amendment is saved (this file is the active pointer for Part 3).
2. **Round 2 gate** — one `grok-4.7-high-fast` reviewer, local files only:
   - **Read:** `AGENTS.md`, `.cursor/rules/non-negotiable-platform.mdc`, `AGENT_FILES/MEMORY.md`, case study Part 3 + §6, `DELIVERABLES/Architecture Document.md`, Round 1 in `cicd/DesignValidation.md`, amended `005-CicdGitOpsLlmops.md`.
   - **Write:** append `## Round 2 — Reviewer (grok-4.7-high-fast)` to `cicd/DesignValidation.md` only.
   - **Forbidden:** web/browser tools.
   - Subagent stuck ~3 min → parent appends same section; note in HANDOFF.
3. **If APPROVED:** Architecture Part 3, `cicd/ai-platform-ci.yml` + deliverable copy (≤100 lines each), MEMORY, TASKS Part 3 checkbox, HANDOFF.
4. **If REJECTED:** HANDOFF only; no workflow, no architecture Part 3.

## Round 1 closure checklist (for reviewer)

- Real git ids in stg pin; `models/IMAGE_DIGEST` sha256; summary matches ids + nonce
- Eval triggered via S3 `triggers/<sha>`; not trust pre-existing summary alone
- `ttft_p95_ms` ≤ 400 (TTFT per Part 2)
- Summary allowlist keys only; `bad-json` on parse errors
- PR = Checkov only, no AWS role; dbt via private CodeBuild + non-zero contract models
- Prod promote schedule-only (`0 13 * * 1`, no dispatch)
- `prd-pin.prev.yaml` + rollout-status revert
- OIDC only on `promote`; IAM Deny `secretsmanager:GetSecretValue` (prose contract)
- Trivy on pinned digest without `ignore-unfixed`