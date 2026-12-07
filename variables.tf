variable "project_name" {
  description = "Lowercase project identifier used in resource names and tags."
  type        = string
  default     = "multi-az-demo"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,18}[a-z0-9]$", var.project_name))
    error_message = "project_name must be 3-20 characters of lowercase letters, numbers, and hyphens, and start and end with a letter or number."
  }
}

variable "environment" {
  description = "Deployment environment name."
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "test", "stage", "prod"], var.environment)
    error_message = "environment must be one of: dev, test, stage, prod."
  }
}

variable "aws_region" {
  description = "AWS region in which to create the infrastructure."
  type        = string
  default     = "us-east-1"
}

variable "availability_zone_count" {
  description = "Number of available Availability Zones to use."
  type        = number
  default     = 2

  validation {
    condition     = var.availability_zone_count >= 2 && var.availability_zone_count <= 6 && floor(var.availability_zone_count) == var.availability_zone_count
    error_message = "availability_zone_count must be a whole number between 2 and 6."
  }
}

variable "vpc_cidr" {
  description = "IPv4 CIDR block for the VPC. It must leave enough address space for two subnets per Availability Zone."
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition = try(
      can(regex("^[0-9.]+/[0-9]+$", var.vpc_cidr)) &&
      can(cidrhost(var.vpc_cidr, 0)) &&
      tonumber(split("/", var.vpc_cidr)[1]) >= 16 &&
      tonumber(split("/", var.vpc_cidr)[1]) <= 24,
      false
    )
    error_message = "vpc_cidr must be an IPv4 CIDR between /16 and /24 so the generated subnets are valid AWS subnet sizes."
  }
}

variable "alb_ingress_cidrs" {
  description = "CIDR blocks allowed to reach the public Application Load Balancer on HTTP."
  type        = list(string)
  default     = ["0.0.0.0/0"]

  validation {
    condition = (
      length(var.alb_ingress_cidrs) > 0 &&
      alltrue([
        for cidr in var.alb_ingress_cidrs :
        can(regex("^[0-9.]+/[0-9]+$", cidr)) && can(cidrhost(cidr, 0))
      ])
    )
    error_message = "alb_ingress_cidrs must contain at least one valid IPv4 CIDR block."
  }
}

variable "instance_type" {
  description = "EC2 instance type for the application Auto Scaling group."
  type        = string
  default     = "t3.micro"
}

variable "min_size" {
  description = "Minimum number of application instances."
  type        = number
  default     = 2
}

variable "desired_capacity" {
  description = "Initial desired number of application instances."
  type        = number
  default     = 2
}

variable "max_size" {
  description = "Maximum number of application instances."
  type        = number
  default     = 4
}

variable "enable_nat_gateway" {
  description = "Create one NAT Gateway per Availability Zone for private subnet egress. NAT Gateways incur hourly and data processing charges."
  type        = bool
  default     = true
}
