variable "name" {
  description = "Name prefix applied to security groups."
  type        = string
}

variable "vpc_id" {
  description = "VPC in which to create the security groups."
  type        = string
}

variable "alb_ingress_cidrs" {
  description = "CIDR blocks allowed to reach the public load balancer over HTTP."
  type        = list(string)
}
