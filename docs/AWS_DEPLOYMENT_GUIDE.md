# Retronium AWS Deployment Guide

Complete guide for first-time deployment of Retronium to AWS using Terraform and GitHub Actions.

---

## Table of Contents

1. [Prerequisites](#prerequisites)
2. [AWS Setup (One-Time)](#aws-setup-one-time)
3. [GitHub Setup](#github-setup)
4. [Terraform Configuration](#terraform-configuration)
5. [Initial Deployment](#initial-deployment)
6. [Ongoing Operations](#ongoing-operations)
7. [Cost Estimation](#cost-estimation)
8. [Troubleshooting](#troubleshooting)

---

## Prerequisites

Before starting, ensure you have:

- [ ] An AWS account with admin access
- [ ] A GitHub account with repository access
- [ ] AWS CLI installed locally (`aws --version`)
- [ ] Terraform installed locally (`terraform --version`) - v1.7+
- [ ] Domain name (optional but recommended): `waryway.com` with Route 53 hosted zone

---

## AWS Setup (One-Time)

### Step 1: Create an EC2 Key Pair

The key pair is used for SSH access to the EC2 instance.

1. Go to **AWS Console** → **EC2** → **Key Pairs**
2. Click **Create key pair**
3. Settings:
   - **Name**: `retronium-key`
   - **Type**: RSA
   - **Format**: .pem (for OpenSSH)
4. Click **Create key pair**
5. **Save the downloaded `.pem` file** securely - you cannot download it again!

```bash
# Set correct permissions on your local machine
chmod 400 ~/Downloads/retronium-key.pem

# Move to SSH directory
mv ~/Downloads/retronium-key.pem ~/.ssh/
```

### Step 2: Create IAM User for Terraform (Local Deployment)

> **Note**: For GitHub Actions, we use OIDC (more secure). This user is only needed for local Terraform runs.

1. Go to **AWS Console** → **IAM** → **Users**
2. Click **Create user**
3. **User name**: `terraform-retronium`
4. Click **Next**
5. Select **Attach policies directly**
6. Attach these policies:
   - `AmazonEC2FullAccess`
   - `AmazonRoute53FullAccess`
   - `AmazonS3FullAccess`
   - `IAMFullAccess`
7. Click **Create user**
8. Click on the user → **Security credentials** → **Create access key**
9. Select **Command Line Interface (CLI)**
10. **Save the Access Key ID and Secret Access Key**

### Step 3: Configure AWS CLI

```bash
aws configure --profile retronium
# Enter:
# - AWS Access Key ID: [from step 2]
# - AWS Secret Access Key: [from step 2]
# - Default region: us-east-1
# - Default output format: json
```

### Step 4: Verify Route 53 Hosted Zone (If Using Custom Domain)

If you own `waryway.com`:

1. Go to **AWS Console** → **Route 53** → **Hosted zones**
2. Verify `waryway.com` exists
3. Note the **Hosted zone ID** (you may need it for troubleshooting)

If the hosted zone doesn't exist, create it and update your domain registrar's nameservers.

---

## GitHub Setup

### Step 1: Move Repository (If Needed)

If moving from `kylewiering/retronium` to `waryway/retronium`:

1. Go to repository **Settings** → **General**
2. Scroll to **Danger Zone** → **Transfer ownership**
3. Transfer to `waryway` organization

### Step 2: Create GitHub Environments

1. Go to **Repository Settings** → **Environments**
2. Click **New environment**
3. Name: `production`
4. Add **Environment protection rules** (optional but recommended):
   - Required reviewers: Add yourself
   - Wait timer: 0 minutes

### Step 3: Add GitHub Secrets

Go to **Repository Settings** → **Secrets and variables** → **Actions** → **Secrets**

Add these secrets:

| Secret Name | Description | How to Get |
|-------------|-------------|------------|
| `AWS_ROLE_ARN` | IAM Role ARN for GitHub OIDC | Created by Terraform (see below) |
| `SSH_PRIVATE_KEY` | Contents of EC2 key pair .pem file | `cat ~/.ssh/retronium-key.pem` |
| `EC2_HOST` | EC2 Elastic IP or domain | From Terraform output |
| `EC2_USER` | SSH username | `ubuntu` (for Ubuntu AMI) |
| `AWS_KEY_PAIR_NAME` | Key pair name | `retronium-key` |
| `DOMAIN_NAME` | Full domain for app | `retronium.waryway.com` |
| `LETSENCRYPT_EMAIL` | Email for SSL certs | Your email address |

#### Getting SSH_PRIVATE_KEY content:

```bash
cat ~/.ssh/retronium-key.pem
# Copy entire output including:
# -----BEGIN RSA PRIVATE KEY-----
# ... (all content)
# -----END RSA PRIVATE KEY-----
```

### Step 4: Add GitHub Variables (Optional)

Go to **Repository Settings** → **Secrets and variables** → **Actions** → **Variables**

| Variable Name | Value | Description |
|---------------|-------|-------------|
| `AWS_REGION` | `us-east-1` | AWS region |
| `DEPLOY_STATIC` | `true` | Enable static file deployment |

---

## Terraform Configuration

### Step 1: Create terraform.tfvars

```bash
cd infrastructure/terraform
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars`:

```hcl
# AWS Region
aws_region = "us-east-1"

# Environment
environment = "production"

# EC2 instance type - t4g.nano is ~$3/month
instance_type = "t4g.nano"

# Your EC2 key pair name (created in AWS Console)
key_pair_name = "retronium-key"

# Domain configuration
domain_name       = "retronium.waryway.com"
root_domain       = "waryway.com"
letsencrypt_email = "your-email@example.com"

# GitHub repository for OIDC
github_repo = "waryway/retronium"

# First time? Set to true. Already have OIDC provider? Set to false.
create_github_oidc = true

# Restrict SSH access to your IP (recommended)
# Find your IP: curl ifconfig.me
allowed_ssh_cidrs = ["YOUR_IP/32"]
```

### Step 2: Initialize Terraform

```bash
cd infrastructure/terraform

# Initialize (downloads providers)
terraform init

# Format check
terraform fmt

# Validate configuration
terraform validate
```

---

## Initial Deployment

### Step 1: Run Terraform Plan

```bash
cd infrastructure/terraform

# Set AWS profile
export AWS_PROFILE=retronium

# Run plan
terraform plan -out=tfplan
```

Review the plan output. It should create:
- 1 EC2 instance (t4g.nano)
- 1 Security Group
- 1 Elastic IP
- 1 Route 53 DNS record (if domain configured)
- 1 IAM Role for GitHub Actions
- 1 IAM OIDC Provider (for GitHub)

### Step 2: Apply Terraform

```bash
terraform apply tfplan
```

**Save the outputs!** You'll need them for GitHub secrets:

```bash
# Save outputs to file
terraform output -json > outputs.json

# View specific outputs
terraform output github_actions_role_arn
terraform output instance_public_ip
terraform output ssh_connection_string
```

### Step 3: Update GitHub Secrets

Now update these GitHub secrets with Terraform outputs:

| Secret | Value From |
|--------|-----------|
| `AWS_ROLE_ARN` | `terraform output github_actions_role_arn` |
| `EC2_HOST` | `terraform output instance_public_ip` |

### Step 4: Wait for EC2 Initialization

The EC2 instance runs a user_data script on first boot. This takes 2-5 minutes.

```bash
# Check cloud-init status
ssh -i ~/.ssh/retronium-key.pem ubuntu@$(terraform output -raw instance_public_ip) \
  'cloud-init status --wait'

# View initialization log
ssh -i ~/.ssh/retronium-key.pem ubuntu@$(terraform output -raw instance_public_ip) \
  'sudo cat /var/log/retronium-init.log'
```

### Step 5: Setup SSL Certificate (If Using Domain)

If DNS is already propagated:

```bash
ssh -i ~/.ssh/retronium-key.pem ubuntu@$(terraform output -raw instance_public_ip)

# On the server:
sudo certbot --nginx -d retronium.waryway.com --non-interactive --agree-tos --email your-email@example.com
```

### Step 6: Trigger First Deployment

Push to main branch or manually trigger the workflow:

1. Go to **Actions** → **Build and Deploy (Bazel)**
2. Click **Run workflow**
3. Check **Deploy to EC2**
4. Click **Run workflow**

### Step 7: Verify Deployment

```bash
# Health check
curl https://retronium.waryway.com/retronium/api/health

# Or if using IP:
curl http://$(terraform output -raw instance_public_ip)/retronium/api/health
```

---

## Ongoing Operations

### Manual Deployment

```bash
# Via GitHub Actions
1. Go to Actions → Build and Deploy (Bazel)
2. Run workflow → Deploy to EC2 = true
```

### SSH Access

```bash
# Using terraform output
$(terraform output -raw ssh_connection_string)

# Or manually
ssh -i ~/.ssh/retronium-key.pem ubuntu@retronium.waryway.com
```

### View Server Logs

```bash
ssh -i ~/.ssh/retronium-key.pem ubuntu@retronium.waryway.com

# Application logs
sudo journalctl -u retronium -f

# Or direct log files
sudo tail -f /var/log/retronium/server.log
sudo tail -f /var/log/retronium/error.log

# Nginx logs
sudo tail -f /var/log/nginx/access.log
sudo tail -f /var/log/nginx/error.log
```

### Restart Services

```bash
# Restart application
sudo systemctl restart retronium

# Restart Nginx
sudo systemctl restart nginx

# Check status
sudo systemctl status retronium
sudo systemctl status nginx
```

### Update Infrastructure

```bash
cd infrastructure/terraform

# Plan changes
terraform plan -out=tfplan

# Apply changes
terraform apply tfplan
```

### Destroy Infrastructure (Cleanup)

⚠️ **Warning**: This deletes everything!

```bash
cd infrastructure/terraform
terraform destroy
```

---

## Cost Estimation

### Minimum Monthly Cost

| Service | Specification | Estimated Cost |
|---------|--------------|----------------|
| EC2 (t4g.nano) | 2 vCPU, 0.5GB RAM | ~$3.00 |
| EBS (8GB gp3) | Root volume | ~$0.64 |
| Elastic IP | When attached | $0.00 |
| Data Transfer | 1GB out | ~$0.09 |
| Route 53 | Hosted zone | ~$0.50 |
| **Total** | | **~$4.23/month** |

### Cost Saving Tips

1. **Use Reserved Instances**: 1-year commitment saves ~40%
2. **Stop when not in use**: EC2 stopped = no compute charges
3. **No EIP when stopped**: Release EIP if instance stopped long-term
4. **Spot instances**: Not recommended for production, but 70% cheaper

---

## Troubleshooting

### GitHub Actions Failing

**Error**: `Could not assume role with OIDC`

**Solution**:
1. Verify `AWS_ROLE_ARN` secret is correct
2. Check the GitHub repo name matches `github_repo` in Terraform
3. Ensure OIDC provider exists in AWS IAM

```bash
# Check OIDC provider
aws iam list-open-id-connect-providers
```

### SSH Connection Refused

**Check**:
1. Security group allows SSH from your IP
2. Instance is running
3. Using correct key pair

```bash
# Verify your IP is allowed
terraform output -raw instance_public_ip
aws ec2 describe-security-groups --group-ids $(terraform output -raw security_group_id) \
  --query 'SecurityGroups[0].IpPermissions[?FromPort==`22`]'
```

### SSL Certificate Issues

**Error**: Let's Encrypt rate limited

**Solution**: Wait 1 hour, or use staging:
```bash
sudo certbot --nginx -d retronium.waryway.com --staging
```

**Error**: DNS not propagated

**Solution**: Wait for DNS TTL, verify with:
```bash
dig retronium.waryway.com
```

### Server Not Responding

```bash
# Check if service is running
sudo systemctl status retronium

# Check if port is open
sudo ss -tlnp | grep 9000

# Check nginx
sudo nginx -t
sudo systemctl status nginx
```

### Viewing Terraform State

```bash
# List resources
terraform state list

# Show specific resource
terraform state show aws_instance.retronium
```

---

## Quick Reference

### Environment Secrets Summary

| Secret | Example Value |
|--------|---------------|
| `AWS_ROLE_ARN` | `arn:aws:iam::123456789:role/retronium-github-actions-role` |
| `SSH_PRIVATE_KEY` | `-----BEGIN RSA PRIVATE KEY-----\n...` |
| `EC2_HOST` | `3.95.123.45` or `retronium.waryway.com` |
| `EC2_USER` | `ubuntu` |
| `AWS_KEY_PAIR_NAME` | `retronium-key` |
| `DOMAIN_NAME` | `retronium.waryway.com` |
| `LETSENCRYPT_EMAIL` | `you@example.com` |

### Useful Commands

```bash
# Terraform
terraform plan              # Preview changes
terraform apply             # Apply changes
terraform output            # Show outputs
terraform destroy           # Delete everything

# SSH to server
ssh -i ~/.ssh/retronium-key.pem ubuntu@retronium.waryway.com

# Server management
sudo systemctl status retronium
sudo systemctl restart retronium
sudo journalctl -u retronium -f

# Health check
curl https://retronium.waryway.com/retronium/api/health
```

### File Locations on Server

| Path | Description |
|------|-------------|
| `/opt/retronium/retronium` | Server binary |
| `/var/www/retronium/` | Static files (HTML, JS, CSS) |
| `/var/log/retronium/` | Application logs |
| `/etc/nginx/sites-available/retronium` | Nginx config |
| `/etc/systemd/system/retronium.service` | Systemd service |

---

## Support

- **Repository**: https://github.com/waryway/retronium
- **Issues**: https://github.com/waryway/retronium/issues

---

*Last updated: February 2025*

