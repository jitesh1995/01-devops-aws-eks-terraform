# Network module: a VPC spread across two or more AZs, with
#   - public subnets  -> route 0.0.0.0/0 to an internet gateway (load balancers, NAT)
#   - private subnets -> route 0.0.0.0/0 to a NAT gateway (EKS worker nodes, pods)
#
# Resources use count over the subnet lists, so index i always means
# "the i-th AZ" across public subnets, private subnets and route tables.

data "aws_availability_zones" "available" {
  # checkov:skip=CKV_AWS_394:Only the first N zones are used (slice below), so a newly added AZ cannot change the set. Pin exact zones with var.azs if needed.
  state = "available"

  # Regular AZs only: excludes Local Zones and Wavelength Zones, which an account
  # may have opted into and which EKS managed node groups don't support.
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

locals {
  subnet_count = length(var.public_subnet_cidrs)

  # Explicit AZs win; otherwise take the first N available zones in the region.
  azs = length(var.azs) > 0 ? var.azs : slice(data.aws_availability_zones.available.names, 0, local.subnet_count)

  nat_gateway_count = var.single_nat_gateway ? 1 : local.subnet_count

  # Tags the AWS Load Balancer Controller uses to discover subnets.
  cluster_tag = var.cluster_name == null ? {} : { "kubernetes.io/cluster/${var.cluster_name}" = "shared" }
}

# Fail at plan time (not halfway through an apply) if the inputs don't line up.
resource "terraform_data" "input_checks" {
  lifecycle {
    precondition {
      condition     = length(var.private_subnet_cidrs) == local.subnet_count
      error_message = "private_subnet_cidrs must have the same number of entries as public_subnet_cidrs (one of each per AZ)."
    }
    precondition {
      condition     = length(local.azs) == local.subnet_count
      error_message = "azs must have one entry per subnet pair (or be left empty)."
    }
  }
}

resource "aws_vpc" "this" {
  cidr_block = var.vpc_cidr

  # Both are required for EKS: nodes register with the control plane by DNS name.
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(var.tags, { Name = "${var.name}-vpc" })
}

# Take over the VPC's default security group and strip all its rules, so nothing
# can accidentally be launched into a group that allows all traffic.
resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id
  tags   = merge(var.tags, { Name = "${var.name}-default-deny" })
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = merge(var.tags, { Name = "${var.name}-igw" })
}

# ---------------------------------------------------------------- subnets

resource "aws_subnet" "public" {
  count = local.subnet_count

  vpc_id            = aws_vpc.this.id
  cidr_block        = var.public_subnet_cidrs[count.index]
  availability_zone = local.azs[count.index]

  # Nothing should get a public IP just by being launched here; load balancers
  # and the NAT gateway get their public addresses explicitly.
  map_public_ip_on_launch = false

  tags = merge(var.tags, local.cluster_tag, {
    Name                     = "${var.name}-public-${local.azs[count.index]}"
    Tier                     = "public"
    "kubernetes.io/role/elb" = "1"
  })
}

resource "aws_subnet" "private" {
  count = local.subnet_count

  vpc_id            = aws_vpc.this.id
  cidr_block        = var.private_subnet_cidrs[count.index]
  availability_zone = local.azs[count.index]

  tags = merge(var.tags, local.cluster_tag, {
    Name                              = "${var.name}-private-${local.azs[count.index]}"
    Tier                              = "private"
    "kubernetes.io/role/internal-elb" = "1"
  })
}

# ---------------------------------------------------------------- NAT

resource "aws_eip" "nat" {
  count  = local.nat_gateway_count
  domain = "vpc"

  tags = merge(var.tags, { Name = "${var.name}-nat-eip-${count.index}" })

  depends_on = [aws_internet_gateway.this]
}

# A NAT gateway must sit in a public subnet so its own traffic can reach the IGW.
resource "aws_nat_gateway" "this" {
  count = local.nat_gateway_count

  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id

  tags = merge(var.tags, { Name = "${var.name}-nat-${local.azs[count.index]}" })

  depends_on = [aws_internet_gateway.this]
}

# ---------------------------------------------------------------- routing

# All public subnets share one route table: they all exit via the same IGW.
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id
  tags   = merge(var.tags, { Name = "${var.name}-public-rt" })
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route_table_association" "public" {
  count = local.subnet_count

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# One private route table per AZ, even with a single NAT gateway. That way
# switching single_nat_gateway to false only changes routes, not associations.
resource "aws_route_table" "private" {
  count = local.subnet_count

  vpc_id = aws_vpc.this.id
  tags   = merge(var.tags, { Name = "${var.name}-private-rt-${local.azs[count.index]}" })
}

resource "aws_route" "private_nat" {
  count = local.subnet_count

  # Single NAT: every AZ uses gateway 0. Per-AZ NAT: AZ i uses gateway i.
  route_table_id         = aws_route_table.private[count.index].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.this[var.single_nat_gateway ? 0 : count.index].id
}

resource "aws_route_table_association" "private" {
  count = local.subnet_count

  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}
