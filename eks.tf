module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.0"
  count   = var.enable_eks ? 1 : 0

  cluster_name    = var.cluster_name
  cluster_version = "1.30"

  # Worker nodes (and the control plane's network interfaces) go in the private
  # subnets; they reach the internet through the NAT gateway, not directly.
  # Managed node groups and IRSA are added in Milestone 2 (see ROADMAP.md).
  vpc_id     = module.network.vpc_id
  subnet_ids = module.network.private_subnet_ids
}
