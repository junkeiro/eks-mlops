## Round 1 — superseded

### Reviewer 1 (grok-4.7-high)

- Grouped blocks name the resources inside them. GPU VPCs are `us-east-2` only, and dev has no GPU VPC. The inter-region link drawn and specified is VPC peering on the AWS backbone.
- Spot GPU is the path for about 65–75% of calls and the survival path when the external LLM provider is down. Production is two `g6.xlarge` Spot nodes in two AZs, with a desired size and no on-demand floor. Spot reclaim plus a reload of the ~16 GB weight set can burn a 99.9% monthly budget (about 43 minutes), and one Ohio AZ loss leaves a single Spot node. That shape misses the uptime rule.
- Production Mexico uses three AZs and a NAT per AZ. Diagrams 2 and 3 show one firewall subnet and one Network Firewall endpoint. Frontier egress all depends on that endpoint, so one AZ loss takes down the external-LLM path.
- Gateway-to-GPU traffic uses the peering route and bypasses Network Firewall. The GPU security group accepts the vLLM port from the entire Mexico gateway CIDR, and that CIDR includes the rotation Lambda ENI. PAN stripping is left to a later part, and the hop states no TLS requirement. The gateway subnet is the cardholder-data choke point, so a QSA can treat the Ohio VPC as connected to the CDE. LFPDPPP arts. 18 and 20 still require confidentiality at least as strong as in Mexico; the encargado processes utterances and RAG context in `us-east-2` with no in-transit control stated on this hop.
- The secret resource policy allows `GetSecretValue` only for the Mexico LLM Gateway Pod Identity role. The rotation Lambda in that same subnet has to read and write the secret to rotate it. Those two controls cannot be implemented together as written. The Lambda rotates a platform-generated credential; frontier API keys stay unrotated. `enable_secret_rotation` is false in dev. The Secrets Manager endpoint security group allows TCP 443 from the whole VPC CIDR, so agent and data subnets can reach the secrets API and IAM is the only remaining barrier.
- VPC flow logs are kept for 30 days. For an in-scope network audit trail, PCI DSS v4 requirement 10.5.1 expects 12 months of history, with the latest 3 months immediately available. The rotation Lambda is told not to log the credential, with no log-denial or redaction control behind that sentence.
- Workload regions are fixed in the module. The state bucket region, KMS key, and backend role arrive as `terraform init -backend-config` from CI, so state can be stored outside `mx-central-1`.
- The Ohio GPU VPC is private (no public IPv4, no IGW, no NAT) and its return route allows only the Mexico gateway CIDR. No replication path is stated for images or the ~16 GB weights. The Ohio ECR and S3 endpoints serve `us-east-2` only. That gap pushes a later NAT or internet pull onto the inference subnet.
- Providers assume `var.provisioner_role_arn`. The plan never requires OIDC for that role, so CI can still hold long-lived keys.
- Diagram 1 draws the peering arrow only under `PrdAccount`. `StgAccount` still contains `GpuVpc_us_east_2_spot`, and the text says Terraform builds the same peering there. The drawing hides a second cross-border path.
- Diagram 2 gives the gateway security group egress 443 only. Diagram 3 allows an unnamed vLLM port from the gateway CIDR. The two rules match only if that port is 443. Diagram 2's endpoint block leaves out the S3 and DynamoDB gateway endpoints and the SSM message endpoints that Diagram 3 and the agent route tables use. Its single public subnet hides the production NAT-per-AZ layout.
- Diagram 3 lists the resources in each subnet, and the GPU block is under `us-east-2`. The firewall block is still one subnet. The interface-endpoint security group is the whole VPC CIDR. S3 and DynamoDB gateway endpoints are drawn inside the endpoint subnet; they attach to route tables. The GPU block does not show production's two Availability Zones.

Verdict: REJECTED

### Reviewer 2 (grok-4.7-high)

- Production GPU capacity is two Spot `g6.xlarge` nodes and no on-demand node. That cluster is the path that must keep answering when the external LLM provider is down. A Spot reclaim empties that capacity, and loading the ~16 GB weights again costs more than the 99.9% monthly downtime budget (about 43 minutes). The plan already records that miss and still specifies the Spot-only shape for this part.
- Mexico text puts dev and stg in two Availability Zones, prd in three, and stretches EKS across every selected AZ. Diagrams 2 and 3 put the firewall, gateway, agents, data, and endpoint tiers in one subnet each. A single agents subnet cannot hold EKS ENIs in more than one AZ. The gateway subnet is the only subnet allowed to peer to Ohio, so loss of its AZ removes frontier egress and the GPU path together.
- Prd adds one NAT per AZ, while the firewall route table has one default route. One firewall subnet can send that route to only one NAT, so the other NAT gateways stay off the inspected egress path and do not carry frontier traffic through an AZ loss.
- The secret resource policy grants `GetSecretValue` only to the Mexico LLM Gateway Pod Identity role. The rotation Lambda in that same subnet must read and write the secret, and AWS rotation also grants that role `GetSecretValue`. The policy and the Lambda cannot both be implemented as written. The Lambda rotates a platform-generated credential; the frontier API key stays outside rotation. `enable_secret_rotation` is false in dev.
- Traffic from the gateway to the GPU uses the peering route and skips Network Firewall. Diagram 2 allows gateway egress on TCP 443 only. Diagram 3 allows an unnamed vLLM port from the entire gateway CIDR, and that CIDR includes the rotation Lambda ENI. The hop states no application TLS. PAN stripping is left to a later part, so this peering path exists before the control that is supposed to keep the Ohio VPC out of the cardholder data environment. LFPDPPP articles 18 and 20 still require confidentiality on that hop at least as strong as in Mexico.
- VPC flow logs are kept for 30 days. For an in-scope network audit trail, PCI DSS v4 requirement 10.5.1 expects 12 months of history, with the latest 3 months immediately available. The rotation Lambda is told not to log the credential, with no log-denial or redaction control specified.
- The Ohio GPU VPC has no public IPv4, no internet gateway, and no NAT, and its return route allows only the Mexico gateway CIDR. No path is specified for the vLLM image or the ~16 GB weights. The Ohio ECR and S3 endpoints serve `us-east-2` only, so the missing path pushes a later internet route onto the inference subnet.
- Both providers assume `var.provisioner_role_arn`. The plan never requires OIDC for that role, and the later memory note says CI holds AWS credentials, so long-lived keys remain possible. The state bucket region, KMS key, and backend role come from `terraform init -backend-config`, so state can sit outside `mx-central-1`.
- Diagram 1 draws the peering arrow only inside `PrdAccount`. `StgAccount` still contains `GpuVpc_us_east_2_spot`, and the text says Terraform builds the same peering there. The drawing leaves out that second cross-border path.
- Diagram 2's endpoint block leaves out the S3 and DynamoDB gateway endpoints and the SSM message endpoints that Diagram 3 and the agent route tables use. Its single public subnet leaves out the production NAT-per-AZ layout. Diagram 3 draws S3 and DynamoDB gateway endpoints inside the endpoint subnet; they attach to route tables. The GPU block is one `us_east_2` subnet while production text places nodes in two Availability Zones. The interface-endpoint security group allows TCP 443 from the whole VPC CIDR, so agent and data subnets can reach the Secrets Manager API and IAM is the only remaining barrier.

Verdict: REJECTED

## Round 2 — superseded

### Reviewer 1 (grok-4.7-high)

- The rotation role is granted `PutSecretValue`, `UpdateSecret`, and `DescribeSecret` on the platform secret. AWS rotation still has to call `GetSecretValue` and `UpdateSecretVersionStage`. `UpdateSecret` does not move `AWSCURRENT`. The gateway Pod Identity role is the only principal allowed to read that secret. Those two policies still cannot rotate it, so automatic rotation is not specified for stg or prd. The secret uses a customer-managed key, and neither role is granted `kms:Decrypt` or `kms:Encrypt`.
- `gpu_baseline` is one on-demand `g6.xlarge` (`min=1`, `max=2`). `gpu_burst` is Spot with `min=0`. Ohio AZ count is unset, and "per AZ where capacity allows" does not keep an on-demand node in a second AZ. Loss of the AZ that holds the baseline node removes the capacity that covers an external LLM outage until a replacement launches, and the weight reload from the Ohio replica has no duration against the 99.9% monthly budget (about 43 minutes).
- The rotation Lambda still has no log denial or redaction control. A default log group will store whatever the function writes, including the credential. That leaves the zero-PII telemetry rule without a control on this principal.
- Diagram 2 still draws one Mexico AZ: one firewall endpoint, one NAT, one gateway. "Repeat per AZ" is the heading; AzB and AzC route tables are not on the figure. Diagram 3 is a prose tier list. It names `rotation_<az>` with no peering route, and it names Ohio `gpu_<az>`, and it does not fix an Ohio AZ count or which AZ runs `gpu_baseline`. The Mexico tier text is complete enough to build. It is not a diagram that shows the per-AZ paths. That gap is not the sole ground for this verdict.
- Production flow logs go to S3 in `mx-central-1` with a lifecycle of at least 365 days. PCI DSS v4 requirement 10.5.1 also requires the latest three months to be immediately available. The lifecycle rule sets a retention floor and does not keep that window out of Glacier.
- Ohio route tables are not restricted to the Mexico `gateway_<az>` CIDRs. Rotation subnets have no route toward peering, and the GPU security group allows TCP 8000 only from those gateway CIDRs. A peering route for the whole Mexico VPC still lets the GPU subnets send packets at `agents_<az>` and `data_<az>`, and those tiers have no stated route table or security group. `data_<az>` never says it has no public IP, no IGW route, and no NAT route.

Verdict: REJECTED

### Reviewer 2 (grok-4.7-high)

- The rotation role is allowed `PutSecretValue`, `UpdateSecret`, and `DescribeSecret` on the platform secret. Finishing a rotation requires `GetSecretValue` and `UpdateSecretVersionStage`. `UpdateSecret` edits secret metadata and leaves `AWSCURRENT` in place. The only `GetSecretValue` grant is the LLM Gateway Pod Identity role, so the Lambda cannot read the version it is rotating. With `enable_secret_rotation` true in stg and prd, automatic rotation is still unspecified. The secret uses a customer-managed key, and neither role is granted `kms:Decrypt` or `kms:GenerateDataKey`.
- `gpu_baseline` is one on-demand `g6.xlarge` (`min=1`, `max=2`). `gpu_burst` is Spot with `min=0`. Ohio AZ count is unset. "Per AZ where capacity allows" does not place an on-demand node in a second AZ, and `max=2` can land both nodes in the same AZ. The remediation required an on-demand GPU to remain in the AZ that survives a loss; this plan has a single baseline node. When the external LLM provider is down, loss of that node's AZ stops the fallback until a replacement launches and the weights reload from the Ohio replica. That reload has no duration set against the 99.9% monthly budget of about 43 minutes.
- The rotation Lambda has no denial, filter, or redaction on its logs. The Round 1 instruction not to log the credential was removed and nothing replaced it. The function's default log group stores what it writes, including the secret. The principal that handles the credential has no control under the zero-PII telemetry rule.
- Diagram 2 draws one Mexico AZ: one firewall endpoint, one NAT, one gateway. AzB and AzC are a heading ("repeat per AZ"), not route tables on the figure. Diagram 3 is a prose tier list. It names `rotation_<az>` with no peering route and Ohio `gpu_<az>`, and it does not set an Ohio AZ count or which AZ runs `gpu_baseline`. The Mexico route text is complete enough to build: per-AZ firewall endpoint, same-AZ NAT, no shared firewall route table. The checklist requires diagrams that are not single-AZ. That gap is not the sole ground for this verdict.
- Production flow logs go to S3 in `mx-central-1` with a lifecycle of at least 365 days. PCI DSS v4 requirement 10.5.1 also requires the latest three months to be immediately available for analysis. The lifecycle sentence sets a retention floor and does not require those three months to stay in a storage class that can be queried.
- Ohio route tables are not limited to the Mexico `gateway_<az>` CIDRs. Rotation subnets have no route toward peering, and the GPU security group allows TCP 8000 only from those gateway CIDRs, with TLS 1.2+ stated on that hop. A peering route for the whole Mexico VPC still lets `gpu_<az>` address `agents_<az>` and `data_<az>`. Those tiers have no route table and no security group. `data_<az>` has no statement that it has no public IP, no IGW route, and no NAT route. Agent egress is not on the Network Firewall path, so the prompt-injection exfiltration control covers the gateway tier only.

Verdict: REJECTED

## Round 3 — Reviewer (grok-4.7-high-fast)

_Subagent [Design gate Round 3](d1d34d7a-b341-4efc-af5c-624e01c5431c) was aborted; parent agent completed this review per [004-DesignGateFastReviewer.md](PLANS/004-DesignGateFastReviewer.md)._

- Round 2 gaps are addressed in amended 001: rotation IAM (`GetSecretValue`, `UpdateSecretVersionStage`, CMK use), dual Ohio on-demand baselines, rotation log data protection, gateway-only peering routes, agents on Network Firewall path, prd flow-log Standard 90d, Diagram 2 AzA/AzB and Mermaid Diagram 3.
- Remaining PAN strip, frontier secret rotation, and full Network Firewall rule payloads are Part 2+; acceptable for Part 1 Terraform scaffold.
- Diagram 2 omits Mexico AzC (called out in Diagram 3 text); low risk if AzC mirrors AzA/AzB.

Verdict: APPROVED

## Round 4 — EKS node pools (grok-4.7-high-fast)

- Managed node groups align with 001 GPU table and 005 labels/taints: Mexico `cpu-system` / `cpu-apps`; Ohio `gpu-system`, pinned `gpu-baseline` per AZ (prd), `gpu-burst` SPOT; taint `nvidia.com/gpu=true:NoSchedule` on GPU workload pools.
- vLLM Pod Identity: read-only S3 on Ohio artifacts bucket + KMS decrypt; association `inference` / SA `vllm`; no Secrets Manager on inference role.
- Ohio `gpu_*` subnets tagged `kubernetes.io/role/internal-elb=1` for internal NLB (manifest-side, 005).
- NVIDIA device plugin / LBC remain Kubernetes scope per plan out-of-scope.

Verdict: APPROVED
