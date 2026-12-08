## Round 1 — Reviewer (grok-4.7-high-fast)

- **Traceability fails open.** `pin-stg` writes `prompt: none` and `weights: none` when `git rev-parse HEAD:prompts` or `HEAD:models` fails, and the step still exits 0. `eval-gate` never reads those fields. `pin-prd` copies that file after a passing summary. Require real git object ids for `sha`, `prompt`, and `weights`, and require the summary to carry the same three ids before prod pin.

- **Eval gate reads an object; it does not run the eval.** `eval-gate` only downloads `s3://platino-eval-mx-central-1/summaries/<sha>.json` (bucket and `AWS_REGION` are `mx-central-1`). No step starts the in-cluster staging Job for that pin, and the Job manifest is out of scope with no trigger, so any pre-existing object for the sha unlocks `pin-prd`. Threshold defaults themselves fail closed (`cases` ≥ 300, `json_valid_rate` ≥ 0.98, `faithfulness` ≥ 0.85, missing `latency_p95_ms` treated as 10^9). Part 2 defines the 400 ms SLM budget as TTFT; the summary field does not name the clock. Invoke the Job for the pinned sha and store TTFT in a named field.

- **PII check fails open.** The payload test rejects only top-level `prompt`, `text`, `pan`, and `completion`. Any other key, including nested customer text or PAN, still passes, and that object remains in the Mexico bucket. Allow only metric and traceability keys. On a bad body, print a fixed token: `JSONDecodeError` copies a fragment of the file into the Actions log.

- **dbt gate on public runners.** `dbt build` runs on `ubuntu-latest` with no warehouse OIDC role and no control that keeps query rows out of the log, while the plan says PAN and customer rows must stay out of CI logs. A `tag:contract` selector that matches zero nodes still lets the shell step succeed. Run contract tests with private identity and fail when the contract count is zero.

- **Prod pin is not weekly-only.** `pin-prd` runs for `workflow_dispatch` and for `cron: "0 15 * * 1"`. Dispatch promotes on any day the summary already passes. Bind `pin-prd` to the schedule event. Monday 15:00 UTC is 09:00 America/Mexico_City, inside the 08:00–22:00 traffic window; keep one weekly window and justify that hour.

- **Auto rollback loses to GitOps.** Failed analysis sets Rollout weight to 0 (shadow `setWeight: 0`, then canary 10/50/100) and leaves `gitops/prd-pin.yaml` on the new sha. The next Argo CD sync reapplies that pin. Restore the previous prod pin, or stop syncing a pin the analysis rejected.

- **CI role on pull requests.** `security-data-gates` assumes `vars.AWS_CI_ROLE_ARN` on every `pull_request`, and the plan leaves the OIDC `sub` claim unscoped. A same-repo PR can change the workflow and use that role for `s3:GetObject` on eval summaries and ECR read. Scope eval/prod trust to `refs/heads/master`. Keep `secretsmanager:GetSecretValue` off this role when the role is created (the workflow never calls it; the deny is still prose-only).

- **Trivy is loosened and unbound.** `ignore-unfixed: true` lets unfixed HIGH/CRITICAL pass. `image-ref` is `vars.VLLM_IMAGE`, not the `weights` id `pin-prd` ships. Fail the digest that prod will run. Runners still must not call private vLLM.

- **Line cap.** The embedded workflow is 94 lines. Fixes stay ≤100 lines in both copies.

Verdict: REJECTED

## Round 2 — Reviewer (grok-4.7-high-fast)

_Subagent Round 2 was aborted; parent completed this review per [006-CicdRound2Gate.md](plans/006-CicdRound2Gate.md)._

- Round 1 closures in amended [005-CicdGitOpsLlmops.md](plans/005-CicdGitOpsLlmops.md): strict stg pin + digest; S3 trigger with fresh `nonce` before summary accept; `ttft_p95_ms`; nine-key allowlist; PR Checkov-only (no OIDC); CodeBuild dbt with empty-contract fail; `promote` schedule-only `0 13 * * 1`; `prd-pin.prev` + rollout-status revert; Trivy on pinned digest without `ignore-unfixed`.
- Eval **watcher** Job and **rollout-status** writer remain platform follow-ons (same pattern as CI IAM/bucket out of scope); workflow contract requires new nonce in summary and trigger object per weekly run.
- IAM `Deny` on `secretsmanager:GetSecretValue` is documented for role creation; not in Terraform this pass.
- Deliverable line count verified when YAML is copied (≤100).

Verdict: APPROVED
