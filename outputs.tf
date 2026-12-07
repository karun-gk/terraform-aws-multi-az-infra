output "application_url" {
  description = "HTTP URL of the multi-AZ application."
  value       = "http://${module.application.load_balancer_dns_name}"
}

output "load_balancer_dns_name" {
  description = "DNS name of the public Application Load Balancer."
  value       = module.application.load_balancer_dns_name
}

output "vpc_id" {
  description = "ID of the VPC."
  value       = module.network.vpc_id
}

output "public_subnet_ids" {
  description = "IDs of the public subnets hosting the load balancer."
  value       = module.network.public_subnet_ids
}

output "private_subnet_ids" {
  description = "IDs of the private subnets hosting application instances."
  value       = module.network.private_subnet_ids
}

output "autoscaling_group_name" {
  description = "Name of the application Auto Scaling group."
  value       = module.application.autoscaling_group_name
}
