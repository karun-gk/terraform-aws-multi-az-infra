# Reusable AWS Multi-AZ Terraform Infrastructure
-Karunakumar Gedela
This Terraform root module creates a small, multi-AZ web application environment:

- A VPC with one public and one private subnet in each selected Availability Zone.
- An internet gateway and public routes for the load balancer.
- One NAT Gateway per Availability Zone by default, with private routes for outbound instance traffic.
- A public Application Load Balancer and private EC2 instances managed by an Auto Scaling group.
- Separate load-balancer and application security groups. Application instances accept HTTP only from the load balancer; SSH ingress is not opened.
- Amazon Linux 2023 instances with encrypted root volumes and IMDSv2 required.

For the full architecture, traffic flows, configuration reference, deployment procedure, operations guidance, cost considerations, and production-readiness gaps, see the [architecture and operations guide](docs/architecture.md).

Pull requests and pushes run formatting, Terraform validation, and mocked architecture tests in GitHub Actions.

For a visual deployment view, see the [AWS architecture diagram](docs/architecture.svg) and the [architecture and operations guide](docs/architecture.md).

## Requirements

- Terraform 1.5 or later.
- Terraform 1.7 or later to run the mocked `terraform test` suite.
- AWS credentials configured through an AWS-supported method (for example, an AWS profile or environment variables).
- Permissions to create VPC, EC2, ELB, Auto Scaling, and related resources.

## Configure and deploy

Run these commands from this directory. Copy the example variables file to a local, ignored `terraform.tfvars` and adjust the region, project, CIDRs, and allowed client networks as needed.

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init
terraform fmt -recursive
terraform validate
terraform test
terraform plan
terraform apply
terraform output application_url
```

By default, the load balancer accepts HTTP from `0.0.0.0/0`. Set `alb_ingress_cidrs` to your own client CIDR ranges to restrict access. This example does not configure HTTPS or a certificate.

## Modules

| Module | Responsibility |
| --- | --- |
| `modules/network` | VPC, public/private subnets, route tables, internet gateway, and optional per-AZ NAT gateways |
| `modules/security` | Load-balancer and application security groups |
| `modules/application` | Application Load Balancer, target group, launch template, and Auto Scaling group |

The root module discovers available Availability Zones and derives subnet CIDRs from `vpc_cidr`. Change `availability_zone_count` to scale the network across more zones. The configured VPC CIDR must be between `/16` and `/24` so the generated `/20`-or-smaller subnets fit AWS subnet sizing rules.

## Cost and state notes

NAT Gateways are billable by the hour and by data processed. The default creates one per Availability Zone for resilient private-subnet egress. Set `enable_nat_gateway = false` to avoid those charges; private instances then have no internet egress, so bootstrapping software from public repositories may fail. EC2 instances and the load balancer also incur charges.

Terraform state is local by default. For team or production use, configure a secured remote backend with locking before applying; do not commit state files, credentials, or `terraform.tfvars`.

To remove the resources created by this configuration:

```bash
terraform destroy
```
