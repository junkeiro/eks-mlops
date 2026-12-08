# 001 Infra setup — Part 1 (execution plan)

## Amendment (002 + 003)

Design amended per [002-InfraDesignRemediation.md](002-InfraDesignRemediation.md) and [003-InfraRound3Gate.md](003-InfraRound3Gate.md) (Round 2 findings in [DesignValidation.md](../DesignValidation.md)).

**Part 1 scope:** `infra/terraform/` for VPC/egress, VPC peering to Ohio GPU VPC (stg and prd), EKS (CPU Mexico + GPU Ohio), KMS, Secrets Manager (Pod Identity read + Lambda rotation), Pod Identity. Scaffold **deliverables** under `DELIVERABLES/` and extend [AGENT_FILES/MEMORY.md](../../AGENT_FILES/MEMORY.md) with IPs/costs for Part 1.

**Design gate:** Rounds 1–2 REJECTED (superseded). **Round 3+** — **one** `grok-4.7-high-fast` reviewer before Terraform (step 4); **local files only** (no web/browser tools). See step 4 **Reviewer invocation**.

---

## Region and compliance

| Choice | Value |
|--------|--------|
| Primary AWS region | `mx-central-1` (Mexico Central) |
| GPU workload region | `us-east-2` (Ohio) — no G6 in Mexico |
| Inter-region connect | **VPC peering only** (not Transit Gateway) |
| Rationale | LFPDPPP data residency; PCI scope control; ops simplicity vs TGW cost/latency for inference path |

**Assumption (CDE / Ohio):** The Ohio GPU VPC is **out of PCI CDE** because only **redacted** inference payloads cross peering (no cleartext PAN). QSA maps CDE to the Mexico gateway/data path where PAN may appear pre-strip. **Promotion gate:** production inference traffic flags in CI stay off until Part 2 PAN strip is merged (documented; not a Terraform bypass).

---

## Accounts and environments

| Environment | AWS account | Mexico VPC | Ohio GPU VPC | Notes |
|-------------|-------------|------------|--------------|-------|
| dev | separate | yes | **no** | CPU-only; mock GPU in namespace |
| stg | separate | yes | yes + **peering** | 1× ON_DEMAND `g6.xlarge`; secret rotation on |
| prd | separate | yes | yes + **peering** | `gpu_baseline_a/b` ON_DEMAND + `gpu_burst` SPOT |

Remote state: S3 + DynamoDB lock **per account**, bucket **must** be in `mx-central-1` (`backend_region == "mx-central-1"` validated in env roots).

**CI:** GitHub Actions **OIDC** → `sts:AssumeRoleWithWebIdentity` on Terraform provisioner role — **no** long-lived access keys in repo or MEMORY. Provider blocks use `assume_role` on that OIDC-fed role.

---

## GPU placement (Ohio)

**Prd Ohio: two AZs** (`us-east-2a`, `us-east-2b`). Stg Ohio: one AZ with one on-demand node (not the production uptime target). Dev: no Ohio VPC.

| Env | Node group | AZ pin | Capacity | min | max | Instance |
|-----|------------|--------|----------|-----|-----|----------|
| prd | `gpu_baseline_a` | `gpu_us-east-2a` | ON_DEMAND | 1 | 1 | `g6.xlarge` |
| prd | `gpu_baseline_b` | `gpu_us-east-2b` | ON_DEMAND | 1 | 1 | `g6.xlarge` |
| prd | `gpu_burst` | either GPU subnet | SPOT | 0 | 2 | `g6.xlarge` |
| stg | `gpu_baseline` | single AZ | ON_DEMAND | 1 | 1 | `g6.xlarge` |

- **HA floor:** One **warm** on-demand node per prd AZ (weights loaded from Ohio S3 replica). Loss of one Ohio AZ leaves the other baseline node serving inference **without** weight reload on the hot path.
- **Cold start (failed AZ replacement):** New node pulls image via Ohio ECR endpoint and weights via Ohio S3 endpoint; budget **≤15 minutes** (within ~43 min monthly 99.9% allowance).
- `gpu_burst` is burst only; it is **not** the HA floor.

Pre-warmed weights: **S3 CRR** Mexico artifacts bucket → Ohio GPU access bucket (encrypted, same account).

**FinOps (Part 1 slice):** Ohio ~**$2,600–$2,700/mo** — 2 on-demand prd baselines + 1 on-demand stg + up to 2 Spot prd burst; fraction of full $10k–$12k platform (Part 5 table).

---

## Mexico VPC — per-AZ layout

**Subnet tiers (one subnet per tier per AZ):** `public_<az>`, `firewall_<az>`, `gateway_<az>`, `rotation_<az>`, `agents_<az>`, `data_<az>`, `endpoints_<az>`.

- **AZ count:** dev/stg 2 AZs; prd **3 AZs** (Mexico). Ohio prd **2 AZs** for GPU baselines.
- **EKS control plane** and CPU node groups span all selected Mexico AZs.
- **Per-AZ egress:** Network Firewall endpoint in `firewall_<az>`; its route table `0.0.0.0/0` → **NAT in same AZ** (`public_<az>`). `gateway_<az>` and `agents_<az>` default `0.0.0.0/0` → **firewall endpoint same AZ** (inspected egress, including agent exfiltration path).
- **Peering routes** appear **only** on `gateway_<az>` route tables (destination = Ohio GPU VPC CIDR). Frontier egress remains **gateway → firewall → NAT** per AZ.
- **`rotation_<az>`, `agents_<az>`, `data_<az>`:** no peering route, **no** public IP, **no** IGW attachment, **no** NAT default route. `data_<az>` and `agents_<az>` security groups **deny ingress** from Ohio GPU CIDR.

Interface VPC endpoints (scoped SGs):

| Endpoint | Allowed sources |
|----------|-----------------|
| `secretsmanager` | `gateway_<az>` + `rotation_<az>` CIDRs, TCP 443 |
| `ecr.api` / `ecr.dkr` | `gateway_<az>`, `agents_<az>` |
| `s3`, `dynamodb` | gateway-type on route tables where applicable |
| `ssm`, `ec2messages`, `ssmmessages` | `agents_<az>` |

---

## Ohio GPU VPC

- Private subnets: `gpu_<az>`, `endpoints_<az>` — **no IGW/NAT**.
- **Return routes:** Ohio GPU route tables allow traffic **only** to Mexico **`gateway_<az>` subnet CIDRs** (not whole Mexico VPC).
- **SG ingress:** TCP **8000**, **TLS 1.2+**, from matching Mexico gateway subnet CIDRs only.
- **Artifact pull:** Ohio **ECR** (replicated `mx-central-1` → `us-east-2`, `vllm/*`) + **S3** via VPC endpoints.

**Paths:** `PathInference` = gateway → peering → vLLM:8000/TLS. `PathFrontier` = gateway/agents → firewall → NAT → IGW (no peering).

---

## Identity and encryption

| Principal | Secrets Manager | KMS (platform secret CMK) |
|-----------|-----------------|---------------------------|
| LLM Gateway (Pod Identity) | `GetSecretValue` only | `kms:Decrypt` |
| Rotation Lambda execution role | `GetSecretValue`, `PutSecretValue`, `UpdateSecretVersionStage`, `DescribeSecret` | `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKey` |
| Frontier API key | **Separate secret** (Part 3) | — |

`enable_secret_rotation`: false dev; true stg/prd. **No** resource policy denying rotation role `GetSecretValue`.

**Rotation Lambda telemetry:** Logs **status only** (success/failure); never `SecretString` or version tokens. CloudWatch log group **data protection policy** masks credential-like patterns (zero PII in telemetry).

---

## Flow logs

| Env | Destination | Retention |
|-----|-------------|-----------|
| dev/stg | CloudWatch Logs (REJECT focus) | ~30 days |
| prd Mexico + prd Ohio | S3 in `mx-central-1` | **≥365 days** total; **first 90 days S3 Standard** (immediately queryable, PCI 10.5.1); transition to Glacier **after day 90** |

---

## Diagram 1 — Accounts, regions, peering

```mermaid
flowchart TB
  subgraph devAccount [DevAccount]
    devMx[MexicoVpc_mx-central-1]
    devState[StateS3_mx-central-1]
  end
  subgraph stgAccount [StgAccount]
    stgMx[MexicoVpc_mx-central-1]
    stgGpu[GpuVpc_Ohio]
    stgState[StateS3_mx-central-1]
    stgMx -->|VPC_peering| stgGpu
  end
  subgraph prdAccount [PrdAccount]
    prdMx[MexicoVpc_mx-central-1]
    prdGpu[GpuVpc_Ohio_2AZ]
    prdState[StateS3_mx-central-1]
    prdMx -->|VPC_peering| prdGpu
  end
  devMx -.-> devState
  stgMx -.-> stgState
  prdMx -.-> prdState
```

---

## Diagram 2 — Traffic paths (prd Mexico AzA and AzB; prd Mexico AzC same pattern)

```mermaid
flowchart TB
  subgraph AzA [AzA_Mexico]
    gwA[gateway_AzA]
    fwA[firewall_AzA]
    natA[NAT_AzA]
    igwA[IGW]
    gwA -->|PathFrontier| fwA --> natA --> igwA
  end
  subgraph AzB [AzB_Mexico]
    gwB[gateway_AzB]
    fwB[firewall_AzB]
    natB[NAT_AzB]
    igwB[IGW]
    gwB -->|PathFrontier| fwB --> natB --> igwB
  end
  subgraph Frontier [Frontier]
    ext[External_LLM_API]
  end
  subgraph Ohio [Ohio_GPU]
    vllmA[gpu_baseline_a_TLS_8000]
    vllmB[gpu_baseline_b_TLS_8000]
  end
  igwA --> ext
  igwB --> ext
  gwA -->|PathInference_peering| vllmA
  gwB -->|PathInference_peering| vllmB
```

---

## Diagram 3 — Subnet inventory (Mermaid)

```mermaid
flowchart TB
  subgraph Mexico_AzA [Mexico_AzA]
    pubA[public_NAT]
    fwA[firewall_NFW_EP]
    gwA[gateway_LLM]
    rotA[rotation_Lambda_no_peering]
    agA[agents_EKS]
    datA[data_private_no_NAT]
    epA[endpoints_ENI]
  end
  subgraph Mexico_AzB [Mexico_AzB]
    pubB[public_NAT]
    fwB[firewall_NFW_EP]
    gwB[gateway_LLM]
    rotB[rotation_Lambda_no_peering]
    agB[agents_EKS]
    datB[data_private_no_NAT]
    epB[endpoints_ENI]
  end
  subgraph Ohio [Ohio_2AZ]
  subgraph gpuAzA [gpu_AzA]
    baseA[gpu_baseline_a_ON_DEMAND]
  end
  subgraph gpuAzB [gpu_AzB]
    baseB[gpu_baseline_b_ON_DEMAND]
  end
  end
  gwA -.->|peering_route_only| baseA
  gwB -.->|peering_route_only| baseB
```

Prd Mexico **AzC** repeats AzA/AzB tier set (no Ohio third AZ). S3/DynamoDB gateway endpoints: **route table associations**, not inside endpoint ENI subnet boxes.

---

## Suggestions for Architecture Document (max 10 assumption lines total in PDF)

1. **PAN does not travel to GPU clusters;** redacted payloads over peering TLS:8000. Prd keeps **one warm on-demand GPU in each of two Ohio AZs** when frontier providers fail; Spot is burst only.
2. (Reserved — assumptions budget per PDF.)

---

## Terraform module tree (execution step 6)

```
infra/terraform/
  modules/platform/
    versions.tf variables.tf outputs.tf
    vpc.tf subnets.tf routes.tf endpoints.tf egress.tf
    kms.tf secrets.tf iam.tf eks.tf
    flow_logs.tf flow_logs_s3.tf
    gpu_vpc.tf gpu_eks.tf peering.tf
    artifact_replication.tf ecr_replication.tf
  envs/dev|stg|prd/
    provider.tf backend.tf variables.tf main.tf terraform.tfvars.example
  .gitignore
```

---

## Official sources (step 7 — Architecture Document)

- [AWS mx-central-1](https://aws.amazon.com/about-aws/global-infrastructure/regions/)
- [EKS Pod Identity](https://docs.aws.amazon.com/eks/latest/userguide/pod-identities.html)
- [VPC peering](https://docs.aws.amazon.com/vpc/latest/peering/what-is-vpc-peering.html)
- [Network Firewall](https://docs.aws.amazon.com/network-firewall/latest/developerguide/what-is-aws-network-firewall.html)
- [Secrets Manager rotation](https://docs.aws.amazon.com/secretsmanager/latest/userguide/rotating-secrets.html)
- [CloudWatch Logs data protection](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/monitor-log-data-patterns.html)
- [S3 cross-region replication](https://docs.aws.amazon.com/AmazonS3/latest/userguide/replication.html)
- [ECR replication](https://docs.aws.amazon.com/AmazonECR/latest/userguide/replication.html)
- [GitHub OIDC with AWS](https://docs.github.com/en/actions/deployment/security-hardening-your-deployments/configuring-openid-connect-with-amazon-web-services)

Ohio cost bullet: 2 on-demand prd + 1 stg + Spot burst (~$2.6k–$2.7k/mo slice).

---

## Execution order

1. **Scaffold** `DELIVERABLES/`, `infra/terraform/` dirs — **done**.
2. **Empty deliverable templates** — **done**.
3. **DesignValidation.md** Rounds 1–2 — **done / superseded**.
4. **Round 3 design gate** (before any Terraform):
   - Archive Round 2 under `## Round 2 — superseded` in [DesignValidation.md](../DesignValidation.md).
   - **Reviewer invocation:** `Task` / `generalPurpose`, `model: grok-4.7-high-fast`. **Read only:** `AGENTS.md`, `.cursor/rules/non-negotiable-platform.mdc`, this 001, `DesignValidation.md` (superseded rounds). **Forbidden:** `WebFetch`, `WebSearch`, browser tools. **Write:** append to `DesignValidation.md` only. If subagent is aborted/stuck, parent agent may append Round 3 per [004-DesignGateFastReviewer.md](004-DesignGateFastReviewer.md).
   - Append `## Round 3 — Reviewer (grok-4.7-high-fast)`; ends with `Verdict: APPROVED` or `Verdict: REJECTED`.
   - If not `APPROVED`: update HANDOFF; **stop**.
   - **Reviewer checklist:**
     - Rotation role completes rotation (`GetSecretValue`, `UpdateSecretVersionStage`, CMK); gateway read-only; frontier key separate.
     - Prd: one warm on-demand GPU per two Ohio AZs; Spot burst only; cold start ≤15 min stated.
     - Rotation logs: status-only + data protection policy.
     - Diagrams: AzA + AzB egress; Diagram 3 Mermaid with Ohio baselines.
     - Prd flow logs: ≥365d; first 90d S3 Standard.
     - Peering: gateway CIDRs only both ways; data/agents private; agents egress via Network Firewall.
     - No GPU in `mx-central-1`; stg + prd peering on Diagram 1; port 8000 TLS; S3 CRR + ECR replication; no Ohio NAT; state `mx-central-1`; CI OIDC only.
5. **If Round 3 APPROVED** — continue steps 6–11.
6. **Terraform** — implement module tree; env roots for dev/stg/prd.
7. **Diagram A** + Architecture official sources + Suggestion 1 in deliverables.
8. **MEMORY.md** — Part 1 regions, peering, GPU groups (after validate).
9. `terraform fmt` + `terraform validate` (each env, `init -backend=false`). **No apply.**
10. **FinOps** appendix — Ohio slice ~$2.6k–$2.7k/mo.
11. **HANDOFF.md**; mark Part 1 in TASKS only after validate succeeds.

---

## Out of scope (Part 1)

Gateway PAN strip (Part 2), frontier secret rotation (Part 3), full $10k FinOps table (Part 5), `terraform apply`, multi-region DR beyond note.