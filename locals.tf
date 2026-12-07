data "aws_availability_zones" "available" {
  state = "available"

  lifecycle {
    postcondition {
      condition     = length(self.names) >= var.availability_zone_count
      error_message = "The selected AWS region does not have enough available Availability Zones for availability_zone_count."
    }
  }
}

locals {
  availability_zones = slice(
    data.aws_availability_zones.available.names,
    0,
    min(var.availability_zone_count, length(data.aws_availability_zones.available.names))
  )

  public_subnet_cidrs = [
    for index in range(length(local.availability_zones)) :
    cidrsubnet(var.vpc_cidr, 4, index)
  ]

  private_subnet_cidrs = [
    for index in range(length(local.availability_zones)) :
    cidrsubnet(var.vpc_cidr, 4, index + length(local.availability_zones))
  ]

  name = "${var.project_name}-${var.environment}"
}
