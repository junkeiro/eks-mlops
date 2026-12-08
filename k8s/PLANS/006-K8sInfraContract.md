# 006 — Align Kubernetes manifests with infra 006

## Scope

Execute after [infra/PLANS/006-InfraEksNodePoolsAndIdentity.md](../../infra/PLANS/006-InfraEksNodePoolsAndIdentity.md) (Round 4 APPROVED). **Do not** edit `infra/terraform/` in this pass.

## Contract (Terraform outputs)

| Key | Value |
|-----|--------|
| Node pool selector | `platino.io/node-pool` = `gpu-baseline`, `gpu-burst`, `cpu-apps`, … |
| Zone (nodes + pods) | `platino.io/zone` = `a` or `b` (not full AZ name) |
| Burst spot | `platino.io/capacity-type=spot` |
| GPU taint | `nvidia.com/gpu=true:NoSchedule` |
| Weights bucket | `platino-<env>-model-artifacts-us-east-2` |
| Pod Identity | ns `inference`, SA `vllm` |

## Manifest changes

- Prd: Rollouts `vllm-baseline-a`, `vllm-baseline-b` (1 rep each); zonal Services `platino.io/zone=a|b`.
- Stg: single `vllm-baseline`, zone `a`; drop `vllm-az-b` Service.
- Burst: nodeSelectors `gpu-burst` + `spot`.
- Mexico gateway + Valkey: `platino.io/node-pool=cpu-apps`.
- Ohio: NVIDIA device plugin DS; NTH DS on burst pool only.
- Deliverable rollout = prd zone-`a` baseline (≤100 lines).

## Infra residuals (HANDOFF only)

- `eks-pod-identity-agent` addon on Ohio cluster
- GPU `ami_type` on node groups
- NVMe launch template for g6 weights path
- AWS Load Balancer Controller IAM

## Validation

`kubectl kustomize` + `kubeconform -kubernetes-version 1.29.0` + datree CRD catalog.