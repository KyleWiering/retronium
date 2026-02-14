# =============================================================================
# Variables
# =============================================================================

variable "aws_region" {
  description = "AWS region for deployment"
  type        = string
  default     = "us-east-1"
}

variable "environment" {
  description = "Deployment environment (production, staging, dev)"
  type        = string
  default     = "production"
}

variable "instance_type" {
  description = "EC2 instance type (t4g.nano is cheapest ARM64)"
  type        = string
  default     = "t4g.nano" # ~$3/month - cheapest Graviton option
}

variable "key_pair_name" {
  description = "Name of the EC2 key pair for SSH access"
  type        = string
}

variable "domain_name" {
  description = "Full domain name for the application (e.g., retronium.waryway.com)"
  type        = string
  default     = ""
}

variable "root_domain" {
  description = "Root domain for Route 53 hosted zone (e.g., waryway.com)"
  type        = string
  default     = "waryway.com"
}

variable "letsencrypt_email" {
  description = "Email for Let's Encrypt SSL certificate notifications"
  type        = string
  default     = ""
}

variable "allowed_ssh_cidrs" {
  description = "CIDR blocks allowed to SSH to the instance"
  type        = list(string)
  default     = ["0.0.0.0/0"] # Restrict in production!
}

variable "github_repo" {
  description = "GitHub repository in format owner/repo"
  type        = string
  default     = "waryway/retronium"
}

variable "create_github_oidc" {
  description = "Whether to create the GitHub OIDC provider (set to false if already exists)"
  type        = bool
  default     = true
}

variable "s3_bucket_name" {
  description = "S3 bucket name for static assets"
  type        = string
  default     = "retronium-static-assets"
}

variable "create_s3_bucket" {
  description = "Whether to create the S3 bucket for static assets"
  type        = bool
  default     = false
}

