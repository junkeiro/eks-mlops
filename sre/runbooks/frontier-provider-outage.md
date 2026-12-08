# Runbook: Primary frontier LLM provider outage

## Symptoms

- Gateway circuit open on primary provider; elevated latency on complex agent steps
- Page `Gateway5xxPage` or manual report of primary API 5xx/timeout
- Secondary frontier still accepting traffic

## Preconditions

- Mexico `llm-gateway` ≥2 replicas; Ohio baselines ready on zonal hostnames (`VLLM_OHIO_AZ_*` in ConfigMap)

## Steps

1. **Verify provider status.** Confirm primary returns 5xx/timeout from gateway metrics/logs (no prompt text in logs). Secondary should succeed on test canary request.
2. **Routing.** Ensure gateway policy routes **simple** steps to Ohio zonal Services (not shared NLB only). Complex steps use **secondary** frontier until primary recovers.
3. **SLM floor.** Two on-demand baselines ≈ **4 SLM req/s** sustained. Shed load with controlled **HTTP 429** rather than unbounded queues if demand exceeds SLM + secondary capacity.
4. **Spend watch.** Secondary carries more tokens; alert FinOps if outage > 1 h.
5. **Recovery.** When primary healthy, close circuit gradually; watch `Gateway5xxPage` and TTFT ticket thresholds.
6. **Do not** disable `PAN_REDACT` or bypass gateway for Ohio inference.

## Related

- GPU pressure during outage: [gpu-oom-queue.md](gpu-oom-queue.md)