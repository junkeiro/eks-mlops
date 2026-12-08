# Runbook: GPU OOM or queue saturation

## Symptoms

- Page `VllmTtftP95High`, `VllmQueueSaturated`, or `VllmKvPressure`
- `kubectl get pods -n inference` shows `OOMKilled` on vLLM containers
- `vllm:num_requests_waiting` > 5 on baseline metrics (Ohio Prometheus)

## Preconditions

- Clusters: Ohio `platino-<env>-mx-gpu`, Mexico gateway healthy
- KEDA `ScaledObject` `vllm-burst` max **2** (do not raise in incident)

## Steps

1. **Confirm scope.** Ohio: `kubectl -n inference get rollout vllm-baseline-a vllm-baseline-b vllm-burst` (prd zonal baselines; stg: single `vllm-baseline`). Note replica counts and burst scale.
2. **Check metrics.** Prometheus `observability`: waiting queue, `vllm:kv_cache_usage_perc`, TTFT histogram on baseline pods.
3. **OOM on baseline.** If one pod OOMKilled and the other AZ baseline is ready (prd: `vllm-baseline-a` / `vllm-baseline-b`), delete only the failed pod: `kubectl -n inference delete pod -l 'app in (vllm-baseline,vllm-baseline-a,vllm-baseline-b)' --field-selector=status.phase=Failed`. Wait for replacement; do **not** scale baselines to zero.
4. **Queue saturation.** If burst < 2 and KEDA not scaling, inspect `ScaledObject` events and Prometheus reachability from KEDA. Fix scrape before manual scale.
5. **Burst at max (2).** Route overflow per Architecture Part 2: gateway sends excess SLM demand to **frontier** (~>8 SLM req/s). Do not cold-start more Spot above Terraform max.
6. **Post-incident.** Record peak SLM req/s, whether frontier carried overflow, and whether weights reload occurred on restarted pods.

## Escalation

- Both baselines unready > 15 min: page secondary on-call; treat as frontier-outage coupling (see [frontier-provider-outage.md](frontier-provider-outage.md)).