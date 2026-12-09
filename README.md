# AWS VPC + EKS with Terraform

![Terraform CI](https://github.com/jitesh1995/01-devops-aws-eks-terraform/actions/workflows/terraform.yml/badge.svg)

Terraform for a minimal AWS VPC with public subnets and an optional EKS cluster, plus a GitHub Actions pipeline that checks formatting and validates the configuration on every push and pull request.

## What it creates

| Resource | Details |
|---|---|
| VPC | `10.0.0.0/16` by default, DNS support and hostnames enabled |
| Public subnets | One per CIDR in `public_subnet_cidrs` (default: 2), auto-assigned public IPs |
| EKS cluster (optional) | Kubernetes 1.30 using the [`terraform-aws-modules/eks`](https://registry.terraform.io/modules/terraform-aws-modules/eks/aws) module v20, created only when `enable_eks = true` |

## Project layout

```
.
├── versions.tf      # Terraform and AWS provider version constraints
├── providers.tf     # AWS provider and region variable
├── variables.tf     # Inputs: VPC CIDR, subnet CIDRs, EKS toggle, cluster name
├── vpc.tf           # VPC and public subnets
├── eks.tf           # Optional EKS module (count-gated by enable_eks)
├── outputs.tf       # VPC ID and subnet IDs
└── .github/workflows/terraform.yml   # CI: fmt, init, validate
```

## Inputs

| Variable | Type | Default | Description |
|---|---|---|---|
| `region` | string | `us-east-1` | AWS region |
| `vpc_cidr` | string | `10.0.0.0/16` | CIDR block for the VPC |
| `public_subnet_cidrs` | list(string) | `["10.0.1.0/24", "10.0.2.0/24"]` | Public subnet CIDRs |
| `enable_eks` | bool | `false` | Create the EKS cluster |
| `cluster_name` | string | `demo-eks` | EKS cluster name |

## Outputs

| Output | Description |
|---|---|
| `vpc_id` | ID of the VPC |
| `public_subnet_ids` | IDs of the public subnets |

## Usage

Validate locally without AWS credentials:

```bash
terraform init -backend=false
terraform fmt -check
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

1. `terraform fmt -check`: fails if any file isn't formatted
2. `terraform init -backend=false`: downloads providers and modules without touching state
3. `terraform validate`: checks the configuration is syntactically and internally valid

No AWS credentials are needed for CI.

## Known limitations and roadmap

This is a starting point, not a production setup yet:

- [ ] Subnets aren't pinned to separate availability zones (EKS requires at least two AZs)
- [ ] No internet gateway or route table, so "public" subnets have no route out yet
- [ ] No private subnets or NAT gateway for worker nodes
- [ ] No EKS managed node group defined
- [ ] Local state only; add an S3 backend with DynamoDB locking
- [ ] Add `tflint` and `checkov` to CI

## License

[MIT](LICENSE)
