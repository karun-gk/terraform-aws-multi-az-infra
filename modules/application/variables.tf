variable "name" {
  description = "Name prefix applied to application resources."
  type        = string
}

variable "vpc_id" {
  description = "VPC in which to create the load balancer and target group."
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnet IDs for the load balancer."
  type        = map(string)
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for application instances."
  type        = map(string)
}

variable "alb_security_group_id" {
  description = "Security group ID attached to the load balancer."
  type        = string
}

variable "app_security_group_id" {
  description = "Security group ID attached to application instances."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type for the application Auto Scaling group."
  type        = string
}

variable "min_size" {
  description = "Minimum number of application instances."
  type        = number
}

variable "desired_capacity" {
  description = "Initial desired number of application instances."
  type        = number
}

variable "max_size" {
  description = "Maximum number of application instances."
  type        = number
}
