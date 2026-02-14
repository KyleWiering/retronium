# =============================================================================
# Retronium AWS Infrastructure
# Terraform configuration for minimal-cost EC2 deployment
# =============================================================================

terraform {
  required_version = ">= 1.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Remote state storage in S3 - uncomment after initial setup
  # backend "s3" {
  #   bucket         = "retronium-terraform-state"
  #   key            = "retronium/terraform.tfstate"
  #   region         = "us-east-1"
  #   encrypt        = true
  #   dynamodb_table = "retronium-terraform-locks"
  # }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "retronium"
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}

# =============================================================================
# Data Sources
# =============================================================================

# Get latest Ubuntu 22.04 AMI for ARM64 (Graviton)
data "aws_ami" "ubuntu_arm64" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-arm64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "architecture"
    values = ["arm64"]
  }
}

# Get default VPC
data "aws_vpc" "default" {
  default = true
}

# Get Route 53 hosted zone if using custom domain
data "aws_route53_zone" "main" {
  count = var.domain_name != "" ? 1 : 0
  name  = var.root_domain
}

# =============================================================================
# Security Group
# =============================================================================

resource "aws_security_group" "retronium" {
  name        = "retronium-${var.environment}-sg"
  description = "Security group for Retronium server"
  vpc_id      = data.aws_vpc.default.id

  # SSH access (restricted to deployer IPs)
  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = var.allowed_ssh_cidrs
  }

  # HTTP (for Let's Encrypt and redirect)
  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # HTTPS
  ingress {
    description = "HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # All outbound traffic
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "retronium-${var.environment}-sg"
  }
}

# =============================================================================
# EC2 Instance (ARM64 Graviton for cost savings)
# =============================================================================

resource "aws_instance" "retronium" {
  ami                    = data.aws_ami.ubuntu_arm64.id
  instance_type          = var.instance_type
  key_name               = var.key_pair_name
  vpc_security_group_ids = [aws_security_group.retronium.id]

  # Enable detailed monitoring (optional - costs extra)
  monitoring = false

  # Root volume - minimal size for cost savings
  root_block_device {
    volume_type           = "gp3"
    volume_size           = 8
    delete_on_termination = true
    encrypted             = true
  }

  # User data script for initial setup
  user_data = base64encode(templatefile("${path.module}/templates/user_data.sh", {
    domain_name = var.domain_name
    email       = var.letsencrypt_email
  }))

  tags = {
    Name = "retronium-${var.environment}"
  }

  lifecycle {
    create_before_destroy = true
  }
}

# =============================================================================
# Elastic IP (for stable DNS)
# =============================================================================

resource "aws_eip" "retronium" {
  domain = "vpc"

  tags = {
    Name = "retronium-${var.environment}-eip"
  }
}

resource "aws_eip_association" "retronium" {
  instance_id   = aws_instance.retronium.id
  allocation_id = aws_eip.retronium.id
}

# =============================================================================
# Route 53 DNS Record (if using custom domain)
# =============================================================================

resource "aws_route53_record" "retronium" {
  count   = var.domain_name != "" ? 1 : 0
  zone_id = data.aws_route53_zone.main[0].zone_id
  name    = var.domain_name
  type    = "A"
  ttl     = 300
  records = [aws_eip.retronium.public_ip]
}

# =============================================================================
# IAM Role for GitHub Actions (OIDC)
# =============================================================================

# GitHub OIDC Provider
resource "aws_iam_openid_connect_provider" "github" {
  count           = var.create_github_oidc ? 1 : 0
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1", "1c58a3a8518e8759bf075b76b750d4f2df264fcd"]

  tags = {
    Name = "github-oidc-provider"
  }
}

# IAM Role for GitHub Actions
resource "aws_iam_role" "github_actions" {
  name = "retronium-github-actions-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Federated = var.create_github_oidc ? aws_iam_openid_connect_provider.github[0].arn : "arn:aws:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/token.actions.githubusercontent.com"
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          }
          StringLike = {
            "token.actions.githubusercontent.com:sub" = "repo:${var.github_repo}:*"
          }
        }
      }
    ]
  })

  tags = {
    Name = "retronium-github-actions-role"
  }
}

data "aws_caller_identity" "current" {}

# IAM Policy for GitHub Actions (minimal permissions)
resource "aws_iam_role_policy" "github_actions" {
  name = "retronium-github-actions-policy"
  role = aws_iam_role.github_actions.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # EC2 describe permissions (for deployment scripts)
      {
        Effect = "Allow"
        Action = [
          "ec2:DescribeInstances",
          "ec2:DescribeInstanceStatus"
        ]
        Resource = "*"
      },
      # S3 permissions for static assets (optional)
      {
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:ListBucket",
          "s3:DeleteObject"
        ]
        Resource = [
          "arn:aws:s3:::${var.s3_bucket_name}",
          "arn:aws:s3:::${var.s3_bucket_name}/*"
        ]
      },
      # CloudFront invalidation (optional)
      {
        Effect = "Allow"
        Action = [
          "cloudfront:CreateInvalidation"
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "aws:ResourceTag/Project" = "retronium"
          }
        }
      }
    ]
  })
}

# =============================================================================
# S3 Bucket for Static Assets (optional, for CDN setup later)
# =============================================================================

resource "aws_s3_bucket" "static_assets" {
  count  = var.create_s3_bucket ? 1 : 0
  bucket = var.s3_bucket_name

  tags = {
    Name = "retronium-static-assets"
  }
}

resource "aws_s3_bucket_public_access_block" "static_assets" {
  count  = var.create_s3_bucket ? 1 : 0
  bucket = aws_s3_bucket.static_assets[0].id

  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_website_configuration" "static_assets" {
  count  = var.create_s3_bucket ? 1 : 0
  bucket = aws_s3_bucket.static_assets[0].id

  index_document {
    suffix = "index.html"
  }

  error_document {
    key = "index.html"
  }
}


