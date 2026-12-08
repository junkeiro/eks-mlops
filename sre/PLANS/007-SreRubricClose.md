# 007 — Close Part 4 rubric gaps (enforcement + wiring)

## Scope

Implements gap closure after [006-SreObservabilityDr.md](006-SreObservabilityDr.md). **No** changes to [cicd/ai-platform-ci.yml](../../cicd/ai-platform-ci.yml). No commit unless José asks.

## Infra

- Mexico EKS `vpc-cni` addon with `ENABLE_NETWORK_POLICY=true`
- Pod Identity `observability/adot-collector` → X-Ray Put* in `mx-central-1`
- SNS topic `${name_prefix}-sre-page` for Alertmanager page route (output ARN)

## K8s

- Gateway OTLP env → `adot-collector.observability:4317`
- Mexico ADOT: `awsxray` exporter; Ohio metrics-only unchanged
- Alertmanager on Mexico + Ohio clusters; route `severity=page` → SNS, `severity=ticket` → email
- Remove stale `k8s/*/base/observability/` trees
- Runbook baseline names `vllm-baseline-a` / `vllm-baseline-b`

## Docs + gate

- Architecture Part 4 path/enforcement updates
- Round 4 `sre/DesignValidation.md` (`grok-4.7-high-fast`)
- MEMORY, HANDOFF