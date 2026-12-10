# 0002: Single NAT gateway by default, per-AZ NAT as an option

- Status: accepted
- Date: 2026-12-09

## Context

EKS worker nodes run in private subnets and need outbound internet access (pulling
images, calling AWS APIs). That goes through a NAT gateway. A NAT gateway lives in
one AZ and costs roughly $0.045/hour (~$32/month) plus data processing, per gateway.

## Decision

The `network` module takes `single_nat_gateway` (default `true`):

- `true`: one NAT gateway in the first public subnet; every private route table points at it.
- `false`: one NAT gateway per AZ; each private route table points at the gateway in its own AZ.

Each AZ always gets its own private route table, so flipping the flag only changes
routes, not subnet associations.

## Alternatives considered

- **Always per-AZ.** Best availability, but doubles the fixed cost of a dev environment for no benefit.
- **NAT instances.** Cheaper but self-managed (patching, failover); not worth it here.
- **No NAT, VPC endpoints only.** Possible for locked-down clusters, but needs endpoints for ECR, S3, STS, EC2, CloudWatch and more, and blocks any other egress. A good later addition alongside NAT, not a replacement.

## Consequences

- Dev is cheap; prod sets `single_nat_gateway = false` in its tfvars (Milestone 3).
- With a single NAT, an outage of that AZ cuts egress for nodes in every AZ, and
  cross-AZ traffic to the NAT incurs inter-AZ data charges.
