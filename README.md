# AWS VPC + EKS with Terraform

![Terraform CI](https://github.com/jitesh1995/01-devops-aws-eks-terraform/actions/workflows/terraform.yml/badge.svg)

Terraform for a production-shaped AWS network (public and private subnets across two or more availability zones, internet gateway, NAT) and an optional EKS cluster, plus a GitHub Actions pipeline that checks formatting and validates the configuration on every push and pull request.

This is the infrastructure half of an EKS platform project; the application that runs on it lives in [`02-sre-ci-cd-pipeline`](https://github.com/jitesh1995/02-sre-ci-cd-pipeline). See [ROADMAP.md](ROADMAP.md) for what's done and what's next, and [docs/LEARNING.md](docs/LEARNING.md) for a walkthrough of each change.

## What it creates

| Resource | Details |
|---|---|
| VPC | `10.0.0.0/16` by default, DNS support and hostnames enabled, default security group locked down |
| Public subnets | One per AZ (default 2 x `/24`), routed to an internet gateway; for load balancers and NAT |
| Private subnets | One per AZ (default 2 x `/20`), routed to a NAT gateway; for EKS nodes and pods |
| NAT gateway(s) | One shared (default) or one per AZ (`single_nat_gateway = false`), each with an Elastic IP |
| EKS cluster (optional) | Kubernetes 1.30 using the [`terraform-aws-modules/eks`](https://registry.terraform.io/modules/terraform-aws-modules/eks/aws) module v20 in the private subnets, created only when `enable_eks = true` |

```mermaid
flowchart TB
  internet((Internet)) <--> igw[Internet gateway]
  subgraph vpc[VPC 10.0.0.0/16]
    subgraph az1[AZ a]
      pub1[Public subnet 10.0.1.0/24<br/>NAT gateway, load balancers]
      priv1[Private subnet 10.0.16.0/20<br/>EKS nodes and pods]
    end
    subgraph az2[AZ b]
      pub2[Public subnet 10.0.2.0/24<br/>load balancers]
      priv2[Private subnet 10.0.32.0/20<br/>EKS nodes and pods]
    end
  end
  igw <--> pub1 & pub2
  priv1 -- 0.0.0.0/0 --> pub1
  priv2 -- "0.0.0.0/0 (single NAT)" --> pub1
```

## Project layout

```
.
├── versions.tf             # Terraform and AWS provider version constraints
├── providers.tf            # AWS provider and region variable
├── variables.tf            # Root inputs
├── network.tf              # Calls modules/network (+ moved blocks from the old layout)
├── eks.tf                  # Optional EKS module (count-gated by enable_eks)
├── outputs.tf              # VPC, subnet and NAT outputs
├── modules/network/        # Reusable VPC module: subnets, IGW, NAT, route tables
├── docs/decisions/         # Architecture decision records (ADRs)
├── docs/LEARNING.md        # Walkthrough of each change
└── .github/workflows/terraform.yml   # CI: fmt, init, validate
```

## Inputs

| Variable | Type | Default | Description |
|---|---|---|---|
| `region` | string | `us-east-1` | AWS region |
| `name` | string | `eks-platform-dev` | Name prefix for all resources |
| `vpc_cidr` | string | `10.0.0.0/16` | CIDR block for the VPC |
| `azs` | list(string) | `[]` | AZs to use; empty = first N in the region |
| `public_subnet_cidrs` | list(string) | `["10.0.1.0/24", "10.0.2.0/24"]` | Public subnet CIDRs, one per AZ |
| `private_subnet_cidrs` | list(string) | `["10.0.16.0/20", "10.0.32.0/20"]` | Private subnet CIDRs, one per AZ |
| `single_nat_gateway` | bool | `true` | One shared NAT gateway instead of one per AZ |
| `enable_eks` | bool | `false` | Create the EKS cluster |
| `cluster_name` | string | `demo-eks` | EKS cluster name (also used in subnet tags) |
| `tags` | map(string) | `Project`, `ManagedBy` | Tags applied to every resource |

## Outputs

| Output | Description |
|---|---|
| `vpc_id` | ID of the VPC |
| `azs` | Availability zones in use |
| `public_subnet_ids` | IDs of the public subnets |
| `private_subnet_ids` | IDs of the private subnets |
| `nat_public_ips` | Egress IPs of the NAT gateway(s) |

## Usage

Validate locally without AWS credentials:

```bash
terraform init -backend=false
terraform fmt -check -recursive
terraform validate
```

Plan and apply against a real AWS account (requires credentials):

```bash
terraform init
terraform plan -var="enable_eks=true"
terraform apply -var="enable_eks=true"
```

Tear everything down when you're done, since EKS bills hourly:

```bash
terraform destroy
```

## CI

`.github/workflows/terraform.yml` runs on every push and pull request:

1. `terraform fmt -check -recursive`: fails if any file (including modules) isn't formatted
2. `terraform init -backend=false`: downloads providers and modules without touching state
3. `terraform validate`: checks the configuration is syntactically and internally valid

No AWS credentials are needed for CI.

## Roadmap

Network foundation is in place. Next up: VPC flow logs, then EKS managed node groups with IRSA and an ECR module, remote state (S3 + DynamoDB), per-environment tfvars, and tflint/checkov in CI. Full plan with checkboxes in [ROADMAP.md](ROADMAP.md).

## License

[MIT](LICENSE)
