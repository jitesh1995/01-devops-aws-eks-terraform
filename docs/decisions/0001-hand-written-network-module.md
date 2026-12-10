# 0001: Write the network module by hand instead of using terraform-aws-modules/vpc

- Status: accepted
- Date: 2026-12-09

## Context

The project needs a VPC with public and private subnets across at least two
availability zones, an internet gateway, NAT, and route tables. The community
module [`terraform-aws-modules/vpc/aws`](https://registry.terraform.io/modules/terraform-aws-modules/vpc/aws)
does all of this and much more (IPv6, VPN gateways, database subnets, ~200 inputs).

This is a portfolio project: being able to explain every resource matters as much
as the result.

## Decision

Write a small local module, `modules/network`, using plain AWS provider resources
(~15 resource blocks, 8 inputs).

## Alternatives considered

- **Community VPC module.** Battle-tested and the usual choice in production.
  Rejected here because it hides the exact routing setup that interviews ask about,
  and most of its surface area would be unused.
- **Keep everything in the root module.** Simplest, but not reusable across
  environments and mixes concerns with EKS.

## Consequences

- Every route, subnet, and NAT decision is visible and reviewable in one file.
- We own maintenance: new features (flow logs, VPC endpoints, IPv6) must be added by hand.
- Moving the original root resources into the module required `moved` blocks so
  existing state is migrated rather than recreated.
- If this grew into a real multi-team platform, switching to the community module
  would be reasonable; the module's outputs are named to match it
  (`vpc_id`, `private_subnet_ids`, `public_subnet_ids`) to keep that swap cheap.
