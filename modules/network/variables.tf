variable "name" {
  description = "Name prefix applied to network resources."
  type        = string
}

variable "vpc_cidr" {
  description = "IPv4 CIDR block for the VPC."
  type        = string
}

variable "availability_zones" {
  description = "Availability Zones used for subnet and NAT Gateway placement."
  type        = list(string)

  validation {
    condition     = length(var.availability_zones) >= 2 && length(distinct(var.availability_zones)) == length(var.availability_zones)
    error_message = "At least two distinct Availability Zones are required for a multi-AZ network."
  }
}

variable "public_subnet_cidrs" {
  description = "One public subnet CIDR per Availability Zone."
  type        = list(string)
}

variable "private_subnet_cidrs" {
  description = "One private subnet CIDR per Availability Zone."
  type        = list(string)
}

variable "enable_nat_gateway" {
  description = "Create one NAT Gateway per Availability Zone."
  type        = bool
  default     = true
}
