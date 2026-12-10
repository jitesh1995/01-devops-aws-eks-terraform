variable "name" {
  description = "Name prefix applied to every resource (e.g. \"eks-platform-dev\")."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC."
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block, e.g. 10.0.0.0/16."
  }
}

variable "azs" {
  description = "Availability zones to spread subnets across. Leave empty to use the first N zones of the region, where N is the number of public subnets."
  type        = list(string)
  default     = []
}

variable "public_subnet_cidrs" {
  description = "One public subnet CIDR per AZ. Public subnets hold internet-facing load balancers and the NAT gateway(s)."
  type        = list(string)

  validation {
    condition     = length(var.public_subnet_cidrs) >= 2
    error_message = "At least two public subnets are required: EKS and ALBs both need subnets in two or more AZs."
  }

  validation {
    condition     = alltrue([for c in var.public_subnet_cidrs : can(cidrhost(c, 0))])
    error_message = "Every entry in public_subnet_cidrs must be a valid IPv4 CIDR block."
  }
}

variable "private_subnet_cidrs" {
  description = "One private subnet CIDR per AZ, same order as public_subnet_cidrs. Worker nodes and pods live here, so size these generously (the VPC CNI gives every pod a VPC IP)."
  type        = list(string)

  validation {
    condition     = alltrue([for c in var.private_subnet_cidrs : can(cidrhost(c, 0))])
    error_message = "Every entry in private_subnet_cidrs must be a valid IPv4 CIDR block."
  }
}

variable "single_nat_gateway" {
  description = "true = one shared NAT gateway (cheaper, fine for dev). false = one NAT gateway per AZ (no cross-AZ dependency, recommended for prod)."
  type        = bool
  default     = true
}

variable "cluster_name" {
  description = "EKS cluster name used in the kubernetes.io/cluster/<name> subnet tag. Leave null if no cluster will use this VPC."
  type        = string
  default     = null
}

variable "tags" {
  description = "Extra tags merged onto every resource."
  type        = map(string)
  default     = {}
}
