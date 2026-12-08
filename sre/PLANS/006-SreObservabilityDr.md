# 006 — Observability, SRE & Disaster Recovery (Part 4)

## Scope

Composer executes this plan after Grok wrote it. No Terraform, no `ai-platform-ci.yml`, no commits unless José asks.

**Locked inputs:** [005-K8sGpuGateway.md](../../k8s/PLANS/005-K8sGpuGateway.md), [MEMORY.md](../../AGENT_FILES/MEMORY.md), [.cursor/rules/non-negotiable-platform.mdc](../../.cursor/rules/non-negotiable-platform.mdc).

---

## Deliverables (this plan)

1. Part 4 sections in [DELIVERABLES/Architecture Document.md](../../DELIVERABLES/Architecture%20Document.md).
2. Design gate → [sre/DesignValidation.md](../DesignValidation.md) (`grok-4.7-high-fast`, local files only).
3. If APPROVED: [sre/runbooks/](../runbooks/) (2 runbooks), Ohio/Mexico observability manifests under [k8s/](../../k8s/), PrometheusRule SLO alerts.
4. Static validation: `kubectl kustomize`, `kubeconform` (Kubernetes 1.29.0).
5. Update MEMORY, HANDOFF, TASKS Part 4.

---

## Rubric mapping (case study Part 4)

### End-to-end tracing

W3C `traceparent` at LLM Gateway after PAN redact. Spans: `gateway.request`, `langgraph.step`, `vector.query`, `llm.vllm` (client, Ohio), `llm.frontier` (client), `erp.call`. vLLM server spans Phase 2; `traceparent` on Ohio HTTP for future join. Ohio: metrics scrape only; traces produced and stored in Mexico (`mx-central-1` contract).

ADOT attribute allowlist: trace ids, span name, route, model, http status, latency, token counts, hashed client id, ACL fingerprint hash, hashed doc ids. Drop prompt, completion, PAN, PII in app + transform processor.

### PII redaction & audit

(1) Gateway middleware with existing `PAN_REDACT`. (2) Mexico ADOT allowlist before export. (3) CloudWatch data protection on app log groups (follow-up; rotation log group pattern in [secrets.tf](../../infra/terraform/modules/platform/secrets.tf)). vLLM: `--disable-log-requests` on baseline/burst containers (vLLM serve flag); no access logs on GPU pods. Forward **only** W3C `traceparent` / `tracestate` to Ohio—no `baggage` or custom headers with user text. Audit: git-reviewed collector; negative regex on Mexico log groups; data-protection audit findings; **quarterly CloudWatch trace sample** in `mx-central-1` proving allowlist keys only (no `prompt`/`pan` attributes); prd flow-log retention alignment. Phase 1 trace/metric export contract: ADOT → **Amazon CloudWatch** (OTLP) in `mx-central-1`; AMP/Managed Grafana Phase 2 follow-up.

**Gateway-only Ohio path:** LangGraph and agents **never** call vLLM directly. All inference egress to GPU CIDR TCP 8000 is denied except pods labeled `app=llm-gateway` via `NetworkPolicy` in Mexico (`k8s/mexico/base/network-ohio-egress.yaml`). Documents compliance despite `agents` subnet sharing `inspected_egress` route to GPU VPC in Terraform ([routes.tf](../../infra/terraform/modules/platform/routes.tf))—application + NP enforce PAN strip at gateway.

### Four SLIs/SLOs (pipelines, retrieval, GPU inference, agents)

Business window Mon–Sat 08:00–22:00 America/Mexico_City. **Page** = SNS on-call. **Ticket** = email warning.

| Domain | SLI | SLO | Page | Ticket |
|--------|-----|-----|------|--------|
| Pipelines | CDC/dbt watermark lag | 99% of 15m windows ≤15m lag | lag >30m for 10m | lag 15–30m for 15m |
| Retrieval | RBAC-filtered query success rate | 99.9% / 30d | 2% budget burn / 1h | P95 latency >800ms / 15m |
| GPU inference | Baseline TTFT P95 | P95 ≤400ms (business window) | TTFT P95 >400ms 5m, OOMKill, waiting>5 @ burst=2 | KV >0.8 / 10m, burst can scale |
| Agents | Gateway flow success after fallback | 99.9% / 30d; 95% of 5m windows P95<3.5s & TTFT<1.2s | 5xx >2% / 5m; both frontier open + both baselines unready | TTFT P95 >1.2s / 15m |

Pipeline lag >30m runbook: follow-up when `data/dbt` exists; page rule satisfies rubric detection.

### Runbooks (2 of 3)

- [gpu-oom-queue.md](../runbooks/gpu-oom-queue.md) — OOM / queue saturation.
- [frontier-provider-outage.md](../runbooks/frontier-provider-outage.md) — primary frontier outage.

### Recovery table (explicit RPO / RTO)

| Scenario | RPO | RTO | Notes |
|----------|-----|-----|-------|
| Single-AZ loss, Mexico gateway | 0 | &lt;5 min | ≥2 replicas, topology spread |
| Single-AZ loss, Ohio GPU (prd) | 0 user-facing while other AZ baseline up | &lt;15 min full capacity | one OD baseline/AZ; weight reload; **stg** 1 node RTO &lt;30 min |
| Single-AZ loss, Valkey (cache) | cache miss | &lt;15 min | recompute entries |
| Logical corruption, git/prompts/manifests | 0 | &lt;30 min | revert + Argo apply |
| Logical corruption, model weights (S3 version) | last async replica (minutes) | &lt;60 min | pin version + pod recycle |
| Logical corruption, vector + warehouse | 15 min (pipeline cadence) | &lt;4 h | restore contract; reindex &lt;30 min; backups follow-up |
| Multi-region | n/a | n/a | Ohio is GPU extension only |

---

## Design gate

**Reviewer:** `Task` / `generalPurpose`, `model: grok-4.7-high-fast`. **Read only:** `AGENTS.md`, `.cursor/rules/non-negotiable-platform.mdc`, `AGENT_FILES/MEMORY.md`, case study Part 4, this file, Architecture Parts 1–2, `k8s/ohio/base/scaledobject-burst.yaml`, `k8s/mexico/base/gateway-config.yaml`, `infra/terraform/modules/platform/routes.tf`. **Forbidden:** WebFetch, WebSearch, browser. **Write:** append `sre/DesignValidation.md` only.

Section: `## Round 1 — Reviewer (grok-4.7-high-fast)`. Final line: `Verdict: APPROVED` or `Verdict: REJECTED`.

Parent fallback per [004-DesignGateFastReviewer.md](../../infra/PLANS/004-DesignGateFastReviewer.md) if subagent stalls ~3 min.

**If REJECTED:** HANDOFF + stop.

**If APPROVED:** implement below.

---

## Kustomize additions (post-approval)

```
k8s/ohio/base/     observability namespace, Prometheus Deployment+Service :9090, metrics-only ADOT, PrometheusRule GPU SLOs
k8s/mexico/base/   observability namespace, Prometheus :9090 (evaluates agent/pipeline/retrieval rules), ADOT→CloudWatch OTLP, network-ohio-egress NetworkPolicy
```

Mexico Prometheus scrapes gateway `/metrics` and placeholder `platino_pipeline_*` / `platino_vector_*` exporters (static 0 lag in dev until dbt ships) so **all four** rule groups attach to a live evaluator; pages wired to same Alertmanager config (SNS) when alerts fire.

Prometheus Service DNS must match ScaledObject: `http://prometheus.observability.svc:9090`.

---

## Follow-up (not this pass)

- Terraform: AMP, Managed Grafana, app log groups, ADOT Pod Identity (`mx-central-1`).
- No Ohio→agents peering for trace export.
- CI ADOT allowlist lint when Part 3 APPROVED.
- Third runbook (pipeline lag >30m), vector/warehouse backups, LangGraph/vector Deployments, Part 5 observability cost line, vLLM log-disable flag check on pinned image.

---

## Execution order

1. Write this plan — done.
2. Design gate → `sre/DesignValidation.md`.
3. On APPROVED: Architecture Part 4, runbooks, k8s manifests, kubeconform.
4. MEMORY, HANDOFF, TASKS.