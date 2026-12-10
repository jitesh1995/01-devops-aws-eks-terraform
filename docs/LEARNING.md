# Learning notes

One section per change: what was built, how it works, and how to talk about it.

---

## 2026-12-09: Reusable network module (Milestone 1)

### What was built

`modules/network`, a local Terraform module that creates a production-shaped VPC:

- a VPC with DNS support and hostnames enabled
- one **public** and one **private** subnet in each of 2+ availability zones
- an **internet gateway** and a public route table (`0.0.0.0/0 -> IGW`)
- one or more **NAT gateways** (with Elastic IPs) and one private route table per AZ (`0.0.0.0/0 -> NAT`)
- the VPC's default security group taken over and emptied (deny-all)
- Kubernetes subnet tags so EKS and the AWS Load Balancer Controller can find the right subnets

The root module (`network.tf`) now just calls the module, and EKS (`eks.tf`) uses the
private subnets instead of the old public ones.

### How it works, step by step

1. **Pick AZs** (`modules/network/main.tf`, `locals`). If `var.azs` is empty, take the
   first N regular zones from `data.aws_availability_zones` (N = number of public
   subnets). The `opt-in-status` filter skips Local Zones.
2. **Check inputs** before creating anything. Variable `validation` blocks check each
   CIDR and require 2+ public subnets. The `terraform_data.input_checks` resource has
   `precondition`s that compare variables to each other (public vs private count),
   which per-variable validation can't do on Terraform < 1.9.
3. **Subnets** use `count`, so index `i` means "AZ i" everywhere: `aws_subnet.public[i]`,
   `aws_subnet.private[i]` and `aws_route_table.private[i]` all line up.
4. **Public routing**: one shared route table with a default route to the IGW, associated with every public subnet.
5. **NAT**: `local.nat_gateway_count` is `1` or `N`. Each NAT gateway sits in a **public**
   subnet (it needs the IGW itself) and gets an Elastic IP as its fixed public address.
6. **Private routing**: one route table per AZ. The default route points to
   `aws_nat_gateway.this[var.single_nat_gateway ? 0 : count.index]`: either everyone
   shares gateway 0, or AZ `i` uses gateway `i`.
7. **`moved` blocks** in `network.tf` tell Terraform that `aws_vpc.main` is now
   `module.network.aws_vpc.this`, so an existing state is migrated, not destroyed.

### Key lines to look at

- `modules/network/main.tf`, `aws_route.private_nat`: the single vs per-AZ NAT switch in one expression.
- `modules/network/main.tf`, subnet `tags`: `kubernetes.io/role/elb = 1` (public, internet-facing LBs) vs `kubernetes.io/role/internal-elb = 1` (private, internal LBs).
- `variables.tf`: private subnets are `/20` (4,091 usable IPs) because the AWS VPC CNI gives **every pod** a real VPC IP; `/24` public subnets only hold LBs and NAT.
- `network.tf`: the `moved` blocks.

### Design choices and alternatives

- Hand-written module vs `terraform-aws-modules/vpc`: see [ADR 0001](decisions/0001-hand-written-network-module.md).
- Single vs per-AZ NAT: see [ADR 0002](decisions/0002-nat-gateway-strategy.md).
- `map_public_ip_on_launch = false` even on public subnets: nothing should become
  internet-reachable just by being launched there. Load balancers and NAT get their
  public IPs explicitly.
- `count` vs `for_each` for subnets: `for_each` keyed by AZ name is more robust to
  reordering, but `count` keeps the "index i = AZ i" mapping across four resource types
  easy to read. Reordering the CIDR lists would force replacement, so treat them as append-only.

### How to run and verify locally

```bash
terraform init -backend=false
terraform fmt -check -recursive
terraform validate
tflint --recursive
checkov -d . --framework terraform
```

Expected checkov result today: one open finding, CKV2_AWS_11 (VPC flow logs), which is
the next roadmap task, plus CKV_TF_1 on the registry EKS module (version-pinned, revisited in Milestone 2).
No AWS credentials are needed for any of these.

### Likely interview questions

1. **What makes a subnet "public" in AWS?**
   Only its route table: a subnet is public if it has a route to an internet gateway.
   There is no "public" flag on the subnet itself.

2. **Why put EKS worker nodes in private subnets, and how do they pull images?**
   They aren't directly reachable from the internet, which shrinks the attack surface.
   Outbound traffic (ECR, Docker Hub, AWS APIs) goes through the NAT gateway in a public
   subnet. VPC endpoints for ECR/S3/STS can later remove even that dependency.

3. **One NAT gateway or one per AZ?**
   One is cheaper (~$32/month each plus data) but is a single point of failure and adds
   cross-AZ data charges. Per-AZ NAT keeps each AZ independent, so prod should use it.
   This module makes it a single boolean.
