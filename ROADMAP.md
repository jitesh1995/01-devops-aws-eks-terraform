# Roadmap: AWS EKS platform (infrastructure)

This repo is the infrastructure half of a two-repo system. The application half,
a FastAPI service that runs on this cluster, lives in
[`02-sre-ci-cd-pipeline`](https://github.com/jitesh1995/02-sre-ci-cd-pipeline).

Rules of the road: everything here must pass `terraform fmt`, `validate`, `tflint`
and `checkov` without AWS credentials. Nothing is ever applied from CI.

## Milestone 1: Network foundation (in progress)

- [x] Reusable `modules/network`: VPC across 2+ AZs with public and private subnets, IGW, NAT, route tables. *Why: EKS needs subnets in at least two AZs, and nodes belong in private subnets.*
- [x] Single vs per-AZ NAT gateway toggle. *Why: show the cost vs availability trade-off explicitly ([ADR 0002](docs/decisions/0002-nat-gateway-strategy.md)).*
- [x] EKS / load balancer subnet tags (`kubernetes.io/role/elb`, `internal-elb`, `kubernetes.io/cluster/<name>`). *Why: the AWS Load Balancer Controller discovers subnets by these tags.*
- [x] `moved` blocks so the refactor doesn't recreate the existing VPC. *Why: safe refactoring of live state.*
- [ ] VPC flow logs (CloudWatch, with retention and an IAM role), toggled by a variable. *Why: network audit trail; currently the one open checkov finding (CKV2_AWS_11).*
- [ ] Module README with inputs/outputs (terraform-docs). *Why: modules should be usable without reading their source.*

## Milestone 2: EKS and ECR modules

- [ ] `modules/eks`: cluster in private subnets, managed node group(s), cluster add-ons (vpc-cni, coredns, kube-proxy). *Why: the platform the app runs on.*
- [ ] IRSA: OIDC provider plus an example IAM role bound to a Kubernetes service account. *Why: pods get least-privilege AWS credentials without node-wide IAM.*
- [ ] Decide: wrap the community `terraform-aws-modules/eks` module or write resources directly (ADR). *Why: trade-off between maintenance burden and explainability.*
- [ ] `modules/ecr`: repository with scan-on-push, immutable tags, lifecycle policy. *Why: where the FastAPI image is pushed.*

## Milestone 3: Environments and remote state

- [ ] `bootstrap/remote-state`: S3 bucket (versioned, encrypted, public access blocked) + DynamoDB lock table. *Why: shared, locked state is a prerequisite for team use.*
- [ ] Backend config example (`backend.hcl`) kept out of the root so CI can still `init -backend=false`.
- [ ] Per-environment tfvars (`envs/dev.tfvars`, `envs/prod.tfvars`): prod uses per-AZ NAT and larger nodes. *Why: same code, different sizing.*

## Milestone 4: CI hardening

- [ ] Add `tflint` (with the AWS ruleset) and `checkov` to the workflow, with any skips justified inline.
- [ ] Validate every module on its own, not just the root.
- [ ] Plan-only job, gated on credentials (OIDC role) being configured; never applies.
- [ ] Pin GitHub Actions versions; least-privilege `permissions:` for the workflow.

## Milestone 5: One system

- [ ] Mermaid architecture diagram covering both repos (VPC, EKS, ECR, CI pipelines, observability).
- [ ] Cross-link the two READMEs; document the end-to-end flow from `git push` to a running pod.
