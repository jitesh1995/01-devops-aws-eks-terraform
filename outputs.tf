output "vpc_id" {
  description = "ID of the VPC"
  value       = module.network.vpc_id
}

output "azs" {
  description = "Availability zones in use"
  value       = module.network.azs
}

output "public_subnet_ids" {
  description = "Public subnet IDs, one per AZ"
  value       = module.network.public_subnet_ids
}

output "private_subnet_ids" {
  description = "Private subnet IDs, one per AZ"
  value       = module.network.private_subnet_ids
}

output "nat_public_ips" {
  description = "Egress IPs of the NAT gateway(s)"
  value       = module.network.nat_public_ips
}
