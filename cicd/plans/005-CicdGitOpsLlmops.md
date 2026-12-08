# 005 CI/CD, GitOps & LLMOps — Part 3 (execution plan)

**Amendment (Round 2):** Closes [Round 1](../DesignValidation.md) findings. Active gate pointer: [006-CicdRound2Gate.md](006-CicdRound2Gate.md).

**Part 3 scope:** [`.github/workflows/ai-platform-ci.yml`](../../DELIVERABLES/.github/workflows/ai-platform-ci.yml) (≤100 lines), [`cicd/ai-platform-ci.yml`](../ai-platform-ci.yml), Part 3 in [Architecture Document](../../DELIVERABLES/Architecture%20Document.md), verdict in [`cicd/DesignValidation.md`](../DesignValidation.md).

**Design gate:** Round 2 — one `grok-4.7-high-fast` reviewer before workflow YAML or architecture Part 3; **local files only**.

**Dependencies:** Part 1 APPROVED; Part 2 APPROVED ([k8s/DesignValidation.md](../../k8s/DesignValidation.md)); TTFT = 400 ms SLM bar ([Architecture Document](../../DELIVERABLES/Architecture%20Document.md) assumption 2).

---

## Region and CI identity

| Choice | Value |
|--------|--------|
| CI AWS region | `mx-central-1` (eval bucket, CodeBuild, ECR pull for Trivy) |
| GitHub → AWS | OIDC on **`promote` job only** (`id-token: write`); `vars.AWS_CI_ROLE_ARN` — **not** Terraform provisioner |
| PR / push (non-promote) | **No** `configure-aws-credentials` (Checkov + git pin only) |
| CI role may | ECR pull; `s3:PutObject` on `triggers/`; `s3:GetObject` on `summaries/`, `rollout-status/`; `codebuild:StartBuild` + `BatchGetBuilds` on `platino-dbt-contracts` |
| CI role must not | `secretsmanager:GetSecretValue` — **explicit Deny** on `*` when IAM is created |
| Trust | `junkeiro/eks-mlops` **`master`** (scheduled + push); reject `pull_request` for this role |

Terraform for role, bucket, CodeBuild, eval watcher Job: **out of scope**; workflow + buildspec below are the contract.

---

## Part 3 rubric mapping

### Security & data gates

- **Checkov:** every `pull_request` and `push`/`schedule`; `infra/terraform`; `soft_fail: false`; no Bridgecrew upload; no external module download.
- **Trivy:** **`promote` only**; image `${{ vars.ECR_REGISTRY }}/vllm@<digest>` from `gitops/stg-pin.yaml`; HIGH/CRITICAL; **`ignore-unfixed` off**; `exit-code: 1`.
- **dbt:** **`aws codebuild start-build --project-name platino-dbt-contracts`** on private subnet; buildspec fails if `dbt ls --select tag:contract --output name` is empty; then `dbt build --select tag:contract`; status-only logs.

### Blocking eval gate

- **When:** `schedule` **`0 13 * * 1`** (07:00 America/Mexico_City, UTC−6); **no** `workflow_dispatch`.
- **Trigger:** fresh `nonce` uploaded to `s3://platino-eval-mx-central-1/triggers/<sha>`; staging watcher starts golden-set Job (manifest out of scope).
- **Summary:** `summaries/<sha>.json`; allowlist keys only: `cases`, `json_valid_rate`, `faithfulness`, `ttft_p95_ms`, `sha`, `prompt`, `weights`, `image`, `nonce`; must match pin + nonce; thresholds: cases ≥300, json ≥0.98, faith ≥0.85, **ttft_p95_ms ≤ 400**.
- GitHub runners never call private vLLM.

### Traceability & progressive delivery

- **Push `master`:** `gitops/stg-pin.yaml` with `sha`, `prompt`, `weights`, `image` (digest); strict `git rev-parse`; no `none` placeholders; `paths-ignore: gitops/**`.
- **Passed eval:** write `gitops/prd-pin.yaml` + backup `gitops/prd-pin.prev.yaml`; `strategy: shadow-then-canary`, `rollback: auto`.
- **Failed rollout analysis:** poll `rollout-status/<sha>.json` allowlist `{result,sha,prompt,weights,image,nonce}`; if not `stable` → restore `prd-pin.prev` or `git rm` pin when prev `absent: true`.
- Argo Rollout steps (Part 2 deliverable follow-on): shadow `setWeight: 0`, canary 10/50/100 + AnalysisTemplate.

---

## CodeBuild buildspec (contract, not a graded file)

```yaml
version: 0.2
phases:
  build:
    commands:
      - dbt deps --project-dir $CODEBUILD_SRC_DIR/data/dbt
      - test -n "$(dbt ls --project-dir $CODEBUILD_SRC_DIR/data/dbt --select tag:contract --output name)"
      - dbt build --project-dir $CODEBUILD_SRC_DIR/data/dbt --select tag:contract --fail-fast
```

---

## Workflow spec (copy after Round 2 APPROVED)

Identical bytes: [`cicd/ai-platform-ci.yml`](../ai-platform-ci.yml) and [DELIVERABLES/.github/workflows/ai-platform-ci.yml](../../DELIVERABLES/.github/workflows/ai-platform-ci.yml). **≤100 lines** or refuse copy.

```yaml
name: ai-platform-ci
on:
  pull_request:
  push:
    branches: [master]
    paths-ignore: ["gitops/**"]
  schedule:
    - cron: "0 13 * * 1"
permissions:
  contents: read
concurrency:
  group: ai-platform-${{ github.ref }}
env:
  AWS_REGION: mx-central-1
  JSON_MIN: "0.98"
  FAITH_MIN: "0.85"
  TTFT_P95_MAX_MS: "400"
jobs:
  checkov:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v6
      - uses: bridgecrewio/checkov-action@v12
        with:
          directory: infra/terraform
          framework: terraform
          soft_fail: false
          download_external_modules: false
          skip_results_upload: true
  pin-stg:
    needs: checkov
    if: github.event_name == 'push' && github.ref == 'refs/heads/master'
    runs-on: ubuntu-latest
    permissions:
      contents: write
    steps:
      - uses: actions/checkout@v6
      - name: Pin staging bundle
        run: set -euo pipefail; p=$(git rev-parse HEAD:prompts); w=$(git rev-parse HEAD:models); i=$(tr -d '[:space:]' < models/IMAGE_DIGEST); echo "$i" | grep -Eq '^sha256:[0-9a-f]{64}$'; mkdir -p gitops; printf 'sha: %s\nprompt: %s\nweights: %s\nimage: %s\n' "$GITHUB_SHA" "$p" "$w" "$i" > gitops/stg-pin.yaml; git config user.email ci@platino.local; git config user.name platino-ci; git add gitops/stg-pin.yaml; git diff --cached --quiet && exit 0; git commit -m "chore: pin staging bundle"; git push
  promote:
    needs: checkov
    if: github.event_name == 'schedule' && github.ref == 'refs/heads/master'
    runs-on: ubuntu-latest
    permissions:
      id-token: write
      contents: write
    steps:
      - uses: actions/checkout@v6
      - uses: aws-actions/configure-aws-credentials@v6.3.2
        with:
          role-to-assume: ${{ vars.AWS_CI_ROLE_ARN }}
          aws-region: ${{ env.AWS_REGION }}
      - id: pin
        run: set -euo pipefail; i=$(awk '/^image:/{print $2}' gitops/stg-pin.yaml); echo "$i" | grep -Eq '^sha256:[0-9a-f]{64}$'; s=$(awk '/^sha:/{print $2}' gitops/stg-pin.yaml); p=$(awk '/^prompt:/{print $2}' gitops/stg-pin.yaml); w=$(awk '/^weights:/{print $2}' gitops/stg-pin.yaml); test -n "$s" && test -n "$p" && test -n "$w"; printf 'image=%s\nsha=%s\nprompt=%s\nweights=%s\n' "$i" "$s" "$p" "$w" >> "$GITHUB_OUTPUT"
      - uses: aquasecurity/trivy-action@0.36.0
        with:
          image-ref: ${{ vars.ECR_REGISTRY }}/vllm@${{ steps.pin.outputs.image }}
          severity: HIGH,CRITICAL
          exit-code: "1"
      - name: Contracts eval and prod pin
        env:
          SHA: ${{ steps.pin.outputs.sha }}
          PROMPT: ${{ steps.pin.outputs.prompt }}
          WEIGHTS: ${{ steps.pin.outputs.weights }}
          IMAGE: ${{ steps.pin.outputs.image }}
        run: set -euo pipefail; id=$(aws codebuild start-build --project-name platino-dbt-contracts --query 'build.id' --output text); ID="$id" python -c "import os,time,subprocess,sys;i=os.environ['ID'];
[((st:=subprocess.check_output(['aws','codebuild','batch-get-builds','--ids',i,'--query','builds[0].buildStatus','--output','text'],text=True).strip())=='SUCCEEDED' and sys.exit(0)) or (st in {'FAILED','FAULT','STOPPED','TIMED_OUT'} and (print(st),sys.exit(1))) or time.sleep(20) for _ in range(12)];sys.exit(1)"; nonce=$(od -An -N16 -tx1 /dev/urandom | tr -d " \n"); printf "nonce: %s\nsha: %s\nprompt: %s\nweights: %s\nimage: %s\n" "$nonce" "$SHA" "$PROMPT" "$WEIGHTS" "$IMAGE" | aws s3 cp - "s3://platino-eval-mx-central-1/triggers/${SHA}"; export NONCE="$nonce"; python -c "import json,os,time,subprocess,sys;b='platino-eval-mx-central-1';sha=os.environ['SHA'];allow={'cases','json_valid_rate','faithfulness','ttft_p95_ms','sha','prompt','weights','image','nonce'}
def g(k):
 p=subprocess.run(['aws','s3','cp',f's3://{b}/{k}',k],capture_output=True);return (json.load(open(k)) if p.returncode==0 else None) if p.returncode==0 else None
for _ in range(12):
 try:
  s=g(f'summaries/{sha}.json')
 except Exception: print('bad-json');sys.exit(1)
 if s and set(s)==allow and not any(isinstance(v,(dict,list)) for v in s.values()) and s['nonce']==os.environ['NONCE'] and s['sha']==sha and s['prompt']==os.environ['PROMPT'] and s['weights']==os.environ['WEIGHTS'] and s['image']==os.environ['IMAGE'] and s['cases']>=300 and s['json_valid_rate']>=float(os.environ['JSON_MIN']) and s['faithfulness']>=float(os.environ['FAITH_MIN']) and s['ttft_p95_ms']<=int(os.environ['TTFT_P95_MAX_MS']): print('ok');sys.exit(0)
 time.sleep(20)
print('eval');sys.exit(1)"; git config user.email ci@platino.local; git config user.name platino-ci; if [ -f gitops/prd-pin.yaml ]; then cp gitops/prd-pin.yaml gitops/prd-pin.prev.yaml; else printf "absent: true\n" > gitops/prd-pin.prev.yaml; fi; printf "sha: %s\nprompt: %s\nweights: %s\nimage: %s\nstrategy: shadow-then-canary\nrollback: auto\n" "$SHA" "$PROMPT" "$WEIGHTS" "$IMAGE" > gitops/prd-pin.yaml; git add gitops/prd-pin.yaml gitops/prd-pin.prev.yaml; git commit -m "chore: promote candidate"; git push; ok=0; for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do aws s3 cp "s3://platino-eval-mx-central-1/rollout-status/${SHA}.json" roll.json 2>/dev/null && NONCE="$nonce" SHA="$SHA" python -c "import json,os,sys;s=json.load(open('roll.json'));a={'result','sha','prompt','weights','image','nonce'};sys.exit(0 if set(s)==a and s['result']=='stable' and s['nonce']==os.environ['NONCE'] and s['sha']==os.environ['SHA'] and not any(isinstance(v,(dict,list)) for v in s.values()) else 1)" && ok=1 && break; sleep 20; done; if [ "$ok" != 1 ]; then if grep -q "^absent: true$" gitops/prd-pin.prev.yaml; then git rm -f gitops/prd-pin.yaml; else cp gitops/prd-pin.prev.yaml gitops/prd-pin.yaml; git add gitops/prd-pin.yaml; fi; git commit -m "chore: revert rejected bundle"; git push; exit 1; fi
```

**Note:** The `run` step uses inline Python; the copy written to disk must be valid YAML (single logical `run` string). Line-count the **file** only, not the markdown fence.

---

## Execution order

1. **005 amended** + **006** pointer — Composer.
2. **Round 2 gate** → append `cicd/DesignValidation.md`.
3. **If APPROVED** — Architecture Part 3, both YAML paths, line count ≤100, MEMORY, TASKS, HANDOFF.
4. **If REJECTED** — HANDOFF only.

---

## Out of scope

Terraform IAM/bucket/CodeBuild, eval watcher Job YAML, Part 2 Rollout canary steps, Parts 4–5, commits unless José asks.