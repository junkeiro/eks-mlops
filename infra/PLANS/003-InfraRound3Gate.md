# 003 Round 2 design fixes and single reviewer

Grok 4.7 writes this plan. Composer 2.5 executes it. Do **not** edit the Cursor plan file. Do **not** run `terraform apply`. Do **not** rewrite [002-InfraDesignRemediation.md](002-InfraDesignRemediation.md) (historical two-reviewer gate).

**Goal:** Fold every Round 2 finding in [DesignValidation.md](../DesignValidation.md) (from `## Round 2 — Reviewer 1`, line 35, through Reviewer 2) into [001-InfraSetUp.md](001-InfraSetUp.md), then run **one** `grok-4.7-high-fast` reviewer (local files only; see [004-DesignGateFastReviewer.md](004-DesignGateFastReviewer.md)). Continue 001 steps 6–11 only if that reviewer ends with `Verdict: APPROVED`.

## Design fixes (must appear in 001 text and diagrams)

- **Secrets rotation (implementable).** Rotation Lambda role on the platform secret: `GetSecretValue`, `PutSecretValue`, `UpdateSecretVersionStage`, `DescribeSecret`. Gateway Pod Identity stays `GetSecretValue` only. CMK: rotation role `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKey`; gateway role `kms:Decrypt` only. No resource policy that denies the rotation role `GetSecretValue`. Frontier API key remains a separate secret (Part 3).
- **GPU floor across Ohio AZs.** Prd Ohio uses **two AZs**. Two on-demand node groups, each pinned to one subnet: `gpu_baseline_a` and `gpu_baseline_b`, each `ON_DEMAND` `min=1` `max=1` `g6.xlarge`. `gpu_burst` stays `SPOT` `min=0` `max=2` and is not the HA floor. Loss of one Ohio AZ leaves the other on-demand node **already warm** (weights on the surviving node; no reload on the inference path). A replacement in the failed AZ pulls image and weights from Ohio ECR and S3 endpoints; budget that cold start at **≤15 minutes**, inside the ~43 minute monthly 99.9% budget. Stg stays one on-demand `g6.xlarge` (not the production uptime target). Dev still has no GPU VPC.
- **FinOps line.** Ohio slice becomes **2 on-demand prd + 1 on-demand stg + up to 2 Spot prd burst** (~$2,600–$2,700/mo). Still a fraction of the $10k–$12k platform; full table stays Part 5. Update Suggestion 1 from “at least one on-demand” to **one warm on-demand GPU in each of two Ohio AZs**.
- **Rotation Lambda telemetry.** The function logs only status (success or failure), never `SecretString` or version tokens. CloudWatch log group uses a **data protection policy** that masks credential-like patterns. This is the control for zero PII in telemetry.
- **Prd flow logs.** S3 in `mx-central-1`, retain **≥365 days**. First **90 days in S3 Standard** (immediately queryable). Transition to Glacier **only after day 90**. Dev/stg stay REJECT-focused CloudWatch ~30 days.
- **Routes and private tiers.** Peering routes exist only on `gateway_<az>` route tables, destination = Ohio GPU CIDRs. Ohio GPU route tables return only to Mexico `gateway_<az>` CIDRs (not the whole Mexico VPC). `rotation_<az>`, `agents_<az>`, and `data_<az>` have **no** peering route, **no** public IP, **no** IGW, and **no** NAT default route. `agents_<az>` and `gateway_<az>` default `0.0.0.0/0` goes to the **same-AZ** Network Firewall endpoint (inspected egress, including agent exfil). GPU security group: TCP **8000** TLS 1.2+ from gateway subnet CIDRs only. Data and agents security groups deny ingress from the Ohio CIDR.
- **Diagrams.** Diagram 2 must draw **AzA and AzB** (prd note AzC), each with gateway → firewall → NAT, plus the peering inference path. Diagram 3 must be Mermaid (not prose only): Mexico tiers per AZ including `rotation`; Ohio `gpu_AzA` / `gpu_AzB` labeled with `gpu_baseline_a` and `gpu_baseline_b`.

## Single-reviewer gate

Replace 001 execution step 4 (and the “Design gate” line under Amendment) so **all future gates use one reviewer**:

- Archive current Round 2 text under `## Round 2 — superseded` in [DesignValidation.md](../DesignValidation.md) (keep the bullets).
- Launch **one** `grok-4.7-high-fast` subagent (`generalPurpose`); **no** web/browser tools. **Read only:** `AGENTS.md`, `.cursor/rules/non-negotiable-platform.mdc`, amended 001, Round 2 in `DesignValidation.md`. **Write:** append Round 3 to `DesignValidation.md` only. Parent fallback per [004-DesignGateFastReviewer.md](004-DesignGateFastReviewer.md) if aborted/stuck.
- It appends `## Round 3 — Reviewer (grok-4.7-high-fast)` with criticism only, ending `Verdict: APPROVED` or `Verdict: REJECTED`.
- If not `APPROVED`: update [AGENT_FILES/HANDOFF.md](AGENT_FILES/HANDOFF.md) and **stop** (no Terraform).
- If `APPROVED`: continue 001 steps 6–11 (Terraform module tree, Diagram A, architecture sources, MEMORY, `fmt`/`validate` with `init -backend=false`, FinOps appendix using the revised Ohio figure, HANDOFF, Part 1 checkbox in TASKS only after validate).

Checklist the single reviewer must verify:

- Rotation role can finish a rotation (`GetSecretValue` + `UpdateSecretVersionStage` + CMK use); gateway is read-only; frontier key separate.
- Prd has one warm on-demand GPU in each of two Ohio AZs; Spot is burst only; cold-start budget stated.
- Rotation logs cannot store the secret (status-only + data protection policy).
- Diagrams show AzA and AzB egress, not a single AZ.
- Prd flow logs: ≥365 days, first 90 days S3 Standard.
- Peering limited to gateway CIDRs both ways; data and agents private; agent egress through Network Firewall.
- Prior checklist still holds: no GPU in `mx-central-1`, stg and prd peering on Diagram 1, port 8000 TLS, S3 CRR + ECR replication, no Ohio NAT, state bucket `mx-central-1`, CI OIDC only.

## Files

- [003-InfraRound3Gate.md](003-InfraRound3Gate.md) — create (this plan body, markdown only).
- [001-InfraSetUp.md](001-InfraSetUp.md) — amend design, diagrams, FinOps, Suggestion 1, step 4 to one reviewer.
- [DesignValidation.md](../DesignValidation.md) — archive Round 2; append Round 3.
- [AGENT_FILES/HANDOFF.md](AGENT_FILES/HANDOFF.md) — after the gate (pass or fail).
- Terraform, deliverables, and MEMORY only if Round 3 is `APPROVED`.
