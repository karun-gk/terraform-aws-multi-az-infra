# AWS Multi-AZ Web Infrastructure

## 1. Purpose and audience

This guide describes the Terraform configuration end to end: the architecture it creates, how requests and outbound traffic flow, how to configure and operate it, and which production concerns are not yet covered. It is intended for engineers who will deploy or maintain the stack and for architects reviewing its boundaries and trade-offs.

The configuration is a reusable baseline for a small HTTP web workload. It is not a complete production platform: it does not configure HTTPS, a remote Terraform backend, application-specific scaling policies, centralized logging, or disaster recovery.

## 2. Architecture at a glance

The stack creates a single-region VPC across a configurable number of Availability Zones (two by default). A public Application Load Balancer accepts client HTTP requests and forwards them to EC2 instances in private subnets. An Auto Scaling group places instances across those private subnets. Each private subnet can use a NAT Gateway in the same AZ for outbound internet access.

![AWS infrastructure architecture](architecture.svg)

The diagram shows the default two-AZ CIDR allocation. AZ names and the specific subnet-to-AZ mapping are selected from the zones available in the configured region; they are not hard-coded. The Application Load Balancer is one logical resource attached to the public subnets in all selected AZs.

### Request and egress flows

1. A client connects to the ALB on TCP port 80. The default client CIDR is `0.0.0.0/0`; set `alb_ingress_cidrs` to restrict it.
2. The ALB listener forwards the request to its HTTP target group.
3. The target group sends traffic to healthy EC2 instances on TCP port 80. The instances have no public IP address. Their security group accepts application traffic only from the ALB security group.
4. For outbound internet traffic, an instance uses the route table for its private subnet. When NAT is enabled, that route sends `0.0.0.0/0` to a NAT Gateway in the same AZ. The NAT Gateway is in a public subnet and uses the VPC Internet Gateway for internet access.
5. The public route table sends `0.0.0.0/0` to the Internet Gateway. There is one shared public route table and one private route table per AZ.

The VPC's implicit local route permits traffic between VPC subnets. NAT Gateways provide outbound translation; they do not create an inbound route to the private instances.

## 3. Resource inventory

| Area | Resources | Configuration and purpose |
| --- | --- | --- |
| VPC | One VPC | DNS support and DNS hostnames enabled. Default IPv4 CIDR is `10.0.0.0/16`. |
| Subnets | One public and one private subnet per selected AZ | Public subnets map public IPs on launch; private subnets do not. Application instances use private subnets. |
| Internet routing | One Internet Gateway, one public route table, one public route per VPC | Public default route (`0.0.0.0/0`) targets the Internet Gateway. |
| Private routing | One private route table per AZ | When NAT is enabled, each table routes `0.0.0.0/0` to its AZ's NAT Gateway. |
| NAT | One NAT Gateway and Elastic IP per AZ when enabled | Resilient, AZ-local outbound internet access. This is a material recurring cost. |
| Ingress | One internet-facing Application Load Balancer | HTTP listener on port 80 across the public subnets. No HTTPS listener or certificate is created. |
| Targeting | One ALB target group | HTTP port 80; `/` health check; accepts status codes `200-399`; 30-second interval; two healthy and three unhealthy checks. |
| Compute | One launch template and one Auto Scaling group | Amazon Linux 2023 AMI resolved through the AWS public SSM parameter; default `t3.micro`; instances span private subnets. |
| Instance bootstrap | EC2 user data | Installs Nginx and writes a small demonstration page. It is an example workload, not an application deployment pipeline. |
| Storage and metadata | Encrypted 8 GiB `gp3` root volume; IMDSv2 required | The root volume is deleted when the instance terminates. Detailed EC2 monitoring is enabled. |
| Security | Two security groups | ALB ingress is configurable; app ingress is restricted to the ALB security group. No SSH ingress is configured. |

### Default network address plan

The root module divides the VPC CIDR into subnets by adding four subnet bits. Public subnet indices start at zero. Private subnet indices start at the number of selected AZs. For the default `/16` VPC and two AZs this gives:

| Subnet | Default CIDR |
| --- | --- |
| Public subnet, AZ A | `10.0.0.0/20` |
| Public subnet, AZ B | `10.0.16.0/20` |
| Private subnet, AZ A | `10.0.32.0/20` |
| Private subnet, AZ B | `10.0.48.0/20` |

`vpc_cidr` is validated to be an IPv4 CIDR between `/16` and `/24`. With the four added subnet bits, the resulting subnet sizes are `/20` through `/28`. The CIDR must also have enough non-overlapping address space for two subnets per selected AZ.

## 4. Security boundaries

### Security-group policy

| Security group | Inbound | Outbound |
| --- | --- | --- |
| ALB | TCP 80 from each CIDR in `alb_ingress_cidrs` (default: `0.0.0.0/0`) | All IPv4 protocols to `0.0.0.0/0` |
| Application | TCP 80, sourced from the ALB security group only | All IPv4 protocols to `0.0.0.0/0` |

There is no direct internet ingress to the application instances, and the configuration does not add SSH ingress. The application uses HTTP behind the ALB; traffic from the ALB to the instance is not encrypted by this example.

### Identity, secrets, and state

- AWS credentials are expected to come from an AWS-supported local credential source, such as a named profile or environment-based credentials. Credentials are not stored in Terraform variables.
- The deploying identity needs permission to discover AZs and read the public AMI parameter, in addition to the permissions required to manage the network, EC2, Auto Scaling, and load-balancing resources.
- No EC2 instance profile or SSM Session Manager permissions are configured. The AMI lookup uses a public AWS SSM parameter at Terraform planning time; this does not grant the instances SSM access.
- Terraform state is local by default. Local state is unsuitable for shared team workflows because it does not provide centralized state storage or remote locking.
- `.gitignore` excludes local state, `.terraform` working data, Terraform plan files, and `terraform.tfvars`. Plan files can contain sensitive values; protect them and do not commit them. The provider lock file is retained to make provider selection repeatable.

## 5. Compute and availability behavior

The Auto Scaling group defaults to `min_size = 2`, `desired_capacity = 2`, and `max_size = 4`, with the group attached to all private subnet IDs. These values set capacity bounds and initial capacity. There is **no target-tracking, step, scheduled, or CPU-based scaling policy** in the current code; the group does not automatically scale above its desired capacity based on load.

The group uses ELB health checks with a 180-second grace period. A launch-template change can trigger a rolling instance refresh with a 50% minimum healthy percentage. Actual replacement timing and distribution are controlled by AWS Auto Scaling.

The AL2023 AMI is resolved from the public SSM parameter named `/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64`. This follows the latest published AMI rather than pinning a specific AMI ID; review plans when the resolved image changes.

## 6. Terraform layout and module responsibilities

```text
.
├── versions.tf
├── providers.tf
├── variables.tf
├── locals.tf
├── main.tf
├── outputs.tf
├── terraform.tfvars.example
├── README.md
├── docs/
│   └── architecture.md
├── tests/
│   └── architecture.tftest.hcl
├── .github/
│   └── workflows/
│       └── terraform.yml
└── modules/
    ├── network/
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    ├── security/
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    └── application/
        ├── main.tf
        ├── variables.tf
        ├── outputs.tf
        └── user_data.sh.tftpl
```

| File/module | Responsibility |
| --- | --- |
| `versions.tf` | Requires Terraform `>= 1.5.0, < 2.0.0` and AWS provider `>= 5.0, < 7.0`. |
| `providers.tf` | Configures the AWS region and default `Project`, `Environment`, and `ManagedBy` tags. |
| `variables.tf` | Declares root inputs and validates project/environment names, AZ count, VPC CIDR, and ALB ingress CIDRs. |
| `locals.tf` | Queries available AZs, derives public/private subnet CIDRs, and builds the resource name prefix. |
| `main.tf` | Composes the network, security, and application modules and passes their inputs/outputs between layers. |
| `outputs.tf` | Exposes the application URL, ALB DNS name, VPC/subnet IDs, and Auto Scaling group name. |
| `modules/network` | Owns VPC resources, subnets, gateways, route tables, associations, and network outputs. |
| `modules/security` | Owns ALB and application security groups and their standalone ingress/egress rules. |
| `modules/application` | Owns the ALB, listener, target group, AMI lookup, launch template, Auto Scaling group, and bootstrap template. |
| `terraform.tfvars.example` | Shows the intended root input format without containing credentials. |
| `tests/architecture.tftest.hcl` | Uses a mocked AWS provider to test the default multi-AZ plan and selected input failures without contacting AWS. |
| `.github/workflows/terraform.yml` | Runs formatting, initialization, validation, and Terraform tests on pushes and pull requests. |

The modules receive names, IDs, CIDRs, subnet maps, and capacity settings as inputs rather than depending on root-only global values. This makes them reusable from another root module, subject to satisfying their input requirements.

### Module contracts

| Module | Key inputs | Outputs consumed by the root or other modules |
| --- | --- | --- |
| `network` | Name, VPC CIDR, distinct AZ names, one public/private CIDR per AZ, and NAT enablement | VPC ID and public/private subnet ID maps keyed by AZ |
| `security` | Name, VPC ID, and ALB ingress CIDRs | ALB and application security-group IDs |
| `application` | Name, VPC ID, subnet maps, security-group IDs, instance type, and capacity bounds | ALB DNS name and Auto Scaling group name |

The root wires these contracts in dependency order: the network provides the VPC and subnet IDs; security groups use the VPC; the application module consumes both the subnet IDs and security-group IDs. The network module exports subnet maps keyed by AZ so their placement remains explicit when the AZ count changes.

## 7. Configuration reference

The complete example is in [`terraform.tfvars.example`](../terraform.tfvars.example). Copy it to `terraform.tfvars` for a local deployment; that file is ignored by Git.

| Input | Default | Description |
| --- | --- | --- |
| `project_name` | `multi-az-demo` | Lowercase project identifier, 3-20 characters. |
| `environment` | `dev` | One of `dev`, `test`, `stage`, or `prod`. |
| `aws_region` | `us-east-1` | AWS region for the stack. |
| `availability_zone_count` | `2` | Number of available AZs to use; must be a whole number from 2 to 6 and available in the region. |
| `vpc_cidr` | `10.0.0.0/16` | IPv4 VPC range; `/16` through `/24`. |
| `alb_ingress_cidrs` | `["0.0.0.0/0"]` | IPv4 CIDRs allowed to connect to the ALB over HTTP. |
| `instance_type` | `t3.micro` | Instance type used by the launch template. |
| `min_size` | `2` | Minimum Auto Scaling group size. |
| `desired_capacity` | `2` | Initial desired group size. |
| `max_size` | `4` | Maximum group size. |
| `enable_nat_gateway` | `true` | Creates one NAT Gateway per AZ and private default routes. |

Capacity inputs must be whole numbers and satisfy `1 <= min_size <= desired_capacity <= max_size`; the application module rejects invalid combinations during planning.

Before deployment, select an unused VPC CIDR that does not overlap with networks you connect to, such as on-premises networks or peered VPCs. Restrict `alb_ingress_cidrs` to the actual client networks whenever possible.

## 8. Deployment procedure

### Prerequisites

- Terraform 1.5 or later installed.
- Terraform 1.7 or later to run the mocked provider tests locally (the GitHub Actions workflow uses Terraform 1.17.3).
- AWS credentials configured locally for the target account.
- An AWS identity authorized to create and manage VPC/subnet/routing resources, security groups, Elastic IPs, NAT Gateways, EC2 launch templates and instances, Auto Scaling groups, and Elastic Load Balancing resources.
- A region with at least the requested number of available AZs and sufficient service quotas.

### Initialize, validate, and review

Run commands from the repository root in a Bash-compatible shell:

```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars before continuing.

terraform init
terraform fmt -recursive -check
terraform validate
terraform plan -out=tfplan
```

Review the plan before applying. Confirm the selected AWS account and region, the CIDR plan, the number of NAT Gateways, ALB ingress ranges, instance sizes/capacity, and the estimated resource changes. A plan is not a cost estimate; consult current AWS pricing for your region and expected data volume.

### Apply and verify

```bash
terraform apply tfplan
terraform output
terraform output application_url
```

Open the returned URL or test it with `curl`. The example page is served by Nginx on the instances. Confirm in AWS that the target group reports healthy targets in the selected AZs and that the Auto Scaling group has the expected capacity.

Terraform may need several minutes to create NAT Gateways, the load balancer, and EC2 instances. Instance bootstrap requires outbound access to package repositories; NAT must be enabled for that access in this configuration.

## 9. Operations and lifecycle

### Day-to-day changes

1. Change values in `terraform.tfvars` or update a module.
2. Run `terraform fmt -recursive -check` and `terraform validate`.
3. Generate and review a new plan before applying.
4. Keep Terraform state backed up and protected. For multiple operators, move to a secured remote backend with locking before sharing responsibility for this stack.

Changing the VPC CIDR, subnet layout, or AZ topology may replace network resources and interrupt connectivity. Treat those changes as migrations: review the plan carefully, check for dependent workloads, and schedule an appropriate change window.

### Destroy

To delete the resources managed by the current state:

```bash
terraform plan -destroy
terraform destroy
```

Review the destroy plan before confirming. This removes the ALB, EC2 capacity, NAT Gateways, Elastic IP allocations, subnets, and VPC resources managed by this root module. It does not delete AWS credentials, external DNS records, or resources not tracked in this state.

## 10. Cost considerations

The main recurring cost drivers are:

- **NAT Gateways:** one per selected AZ by default; each incurs hourly and data-processing charges.
- **EC2:** the running instances, plus any data transfer and detailed monitoring charges.
- **Application Load Balancer:** hourly and capacity-unit charges, plus data transfer.
- **Elastic IPs and data transfer:** review current regional AWS pricing and applicable conditions.

For a low-cost disposable test, `enable_nat_gateway = false` removes NAT Gateways and private default routes. The instances will then lack general internet egress, so the Nginx bootstrap may fail to download packages. This is a cost trade-off, not an equivalent high-availability network design.

## 11. Current scope and production-readiness gaps

The following are intentionally outside the current implementation and should be assessed before production use:

- HTTPS termination, ACM certificate management, and HTTP-to-HTTPS redirection.
- A restricted ingress CIDR (the default allows HTTP from all IPv4 addresses).
- A remote Terraform backend, state encryption/access controls, locking, and a state recovery procedure.
- Dynamic Auto Scaling policies, alarms, load tests, and capacity planning.
- Application deployment and release management beyond the demonstration Nginx user data.
- An EC2 instance profile, SSM Session Manager access, or another controlled administration path.
- WAF, VPC Flow Logs, centralized application/load-balancer logs, alerting, and audit/retention policies.
- Backup and recovery requirements, multi-region failover, and recovery-time/recovery-point objectives.
- Egress restriction: application and ALB security groups currently allow all IPv4 outbound traffic.
- IPv6 routing and IPv6 security-group rules.
- A private dependency mirror or other bootstrap strategy for deployments without NAT egress.

The two-AZ ALB and Auto Scaling placement improve availability within one region, but do not by themselves provide a complete disaster-recovery strategy.

## 12. Troubleshooting

| Symptom | Checks |
| --- | --- |
| Terraform reports too few AZs | Confirm the selected region and `availability_zone_count`; the region must have the requested number of available AZs. |
| Subnet CIDR or overlap errors | Confirm `vpc_cidr` is `/16` through `/24`, does not overlap connected networks, and leaves room for two subnets per AZ. |
| ALB has no healthy targets | Check instance launch/bootstrap status, target group port/path, app security-group source, private subnet routing, and Auto Scaling group health events. |
| Nginx bootstrap fails | Confirm NAT is enabled and available, the private route table points to the same-AZ NAT Gateway, and outbound DNS/HTTP(S) is permitted. |
| Terraform cannot create resources | Check the active AWS identity, account/region, IAM permissions, service quotas, and provider initialization output. |
| Unexpected ongoing cost | Inspect NAT Gateways, Elastic IPs, EC2 instances, the ALB, and data transfer in the AWS billing tools; `terraform destroy` only removes resources tracked by this state. |

## 13. Outputs and source references

After an apply, `terraform output` exposes:

- `application_url` — HTTP URL for the ALB.
- `load_balancer_dns_name` — ALB DNS name.
- `vpc_id` — VPC identifier.
- `public_subnet_ids` and `private_subnet_ids` — subnet IDs keyed by AZ.
- `autoscaling_group_name` — Auto Scaling group name.

For implementation details, start with [`main.tf`](../main.tf), [`variables.tf`](../variables.tf), [`modules/network`](../modules/network/main.tf), [`modules/security`](../modules/security/main.tf), and [`modules/application`](../modules/application/main.tf). The shorter setup guide is in [`README.md`](../README.md).

## 14. Before publishing

- Review `terraform.tfvars` locally, then confirm it is not staged or committed. Do not publish AWS credentials, state files, saved plans, or account-specific data.
- For a public demo, replace the default `0.0.0.0/0` ALB ingress with an appropriate client CIDR, or clearly state that the sample listener is intentionally public.
- Decide which open-source license, if any, you want to apply; no license is selected by this project.
- Create or select the intended GitHub repository and verify the Actions workflow passes before sharing the repository URL.
