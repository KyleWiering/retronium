# Retronium Infrastructure

Terraform configuration for deploying Retronium to AWS.

## Quick Start

See the full deployment guide: [AWS Deployment Guide](../docs/AWS_DEPLOYMENT_GUIDE.md)

## Prerequisites

- Terraform 1.7+
- AWS CLI configured
- EC2 Key Pair created in AWS Console

## Files

| File | Description |
|------|-------------|
| `main.tf` | Main infrastructure resources |
| `variables.tf` | Input variables |
| `outputs.tf` | Output values |
| `terraform.tfvars.example` | Example variable values |
| `templates/user_data.sh` | EC2 instance bootstrap script |
| `backend-setup.tf.example` | Optional remote state setup |

## Usage

```bash
# Copy example variables
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your values

# Initialize
terraform init

# Plan
terraform plan -out=tfplan

# Apply
terraform apply tfplan

# Destroy (cleanup)
terraform destroy
```

## Resources Created

- **EC2 Instance** (t4g.nano ARM64 Graviton) - ~$3/month
- **Elastic IP** - Stable public IP
- **Security Group** - Ports 22, 80, 443
- **Route 53 Record** - DNS for custom domain (optional)
- **IAM Role** - For GitHub Actions OIDC authentication
- **IAM OIDC Provider** - GitHub Actions identity federation

## Cost

Estimated monthly cost: **~$4-5/month** (minimal configuration)

## Outputs

After `terraform apply`:

```bash
terraform output instance_public_ip      # EC2 IP address
terraform output ssh_connection_string   # SSH command
terraform output github_actions_role_arn # ARN for GitHub secrets
terraform output health_check_url        # API health endpoint
```

