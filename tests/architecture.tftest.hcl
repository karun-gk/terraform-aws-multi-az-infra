mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = {
      names = ["us-east-1a", "us-east-1b"]
    }
  }

  mock_data "aws_ssm_parameter" {
    defaults = {
      value = "ami-12345678"
    }
  }
}

run "plans_multi_az_stack" {
  command = plan

  variables {
    project_name            = "multi-az-test"
    environment             = "dev"
    aws_region              = "us-east-1"
    availability_zone_count = 2
    vpc_cidr                = "10.0.0.0/16"
    alb_ingress_cidrs       = ["192.0.2.0/24"]
    instance_type           = "t3.micro"
    min_size                = 2
    desired_capacity        = 2
    max_size                = 4
    enable_nat_gateway      = true
  }

  assert {
    condition     = length(module.network.public_subnet_ids) == 2
    error_message = "The default plan must create one public subnet per selected AZ."
  }

  assert {
    condition     = length(module.network.private_subnet_ids) == 2
    error_message = "The default plan must create one private subnet per selected AZ."
  }

  assert {
    condition     = local.public_subnet_cidrs == ["10.0.0.0/20", "10.0.16.0/20"]
    error_message = "The default VPC plan must derive the expected public subnet CIDRs."
  }

  assert {
    condition     = local.private_subnet_cidrs == ["10.0.32.0/20", "10.0.48.0/20"]
    error_message = "The default VPC plan must derive the expected private subnet CIDRs."
  }
}

run "rejects_vpc_cidr_outside_subnet_design" {
  command = plan

  variables {
    project_name            = "multi-az-test"
    environment             = "dev"
    aws_region              = "us-east-1"
    availability_zone_count = 2
    vpc_cidr                = "10.0.0.0/28"
    alb_ingress_cidrs       = ["192.0.2.0/24"]
    instance_type           = "t3.micro"
    min_size                = 2
    desired_capacity        = 2
    max_size                = 4
    enable_nat_gateway      = true
  }

  expect_failures = [var.vpc_cidr]
}

run "rejects_az_count_greater_than_available" {
  command = plan

  variables {
    project_name            = "multi-az-test"
    environment             = "dev"
    aws_region              = "us-east-1"
    availability_zone_count = 3
    vpc_cidr                = "10.0.0.0/16"
    alb_ingress_cidrs       = ["192.0.2.0/24"]
    instance_type           = "t3.micro"
    min_size                = 2
    desired_capacity        = 2
    max_size                = 4
    enable_nat_gateway      = true
  }

  expect_failures = [data.aws_availability_zones.available]
}
