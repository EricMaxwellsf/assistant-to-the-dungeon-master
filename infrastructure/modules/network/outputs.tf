output "network_id" {
  description = "Cloud network or VPC identifier."
  value       = "${var.project}-${var.environment}-network"
}

output "private_network_id" {
  description = "Identifier for private subnets or an equivalent private network segment."
  value       = "${var.project}-${var.environment}-private"
}
