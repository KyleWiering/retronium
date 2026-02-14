# =============================================================================
# Outputs
# =============================================================================

output "instance_id" {
  description = "EC2 instance ID"
  value       = aws_instance.retronium.id
}

output "instance_public_ip" {
  description = "Elastic IP address of the instance"
  value       = aws_eip.retronium.public_ip
}

output "instance_public_dns" {
  description = "Public DNS name of the instance"
  value       = aws_instance.retronium.public_dns
}

output "security_group_id" {
  description = "Security group ID"
  value       = aws_security_group.retronium.id
}

output "domain_name" {
  description = "Domain name for the application"
  value       = var.domain_name != "" ? var.domain_name : aws_eip.retronium.public_ip
}

output "github_actions_role_arn" {
  description = "ARN of the IAM role for GitHub Actions"
  value       = aws_iam_role.github_actions.arn
}

output "ssh_connection_string" {
  description = "SSH connection string"
  value       = "ssh -i ~/.ssh/${var.key_pair_name}.pem ubuntu@${aws_eip.retronium.public_ip}"
}

output "health_check_url" {
  description = "URL to check server health"
  value       = var.domain_name != "" ? "https://${var.domain_name}/retronium/api/health" : "http://${aws_eip.retronium.public_ip}/retronium/api/health"
}

output "application_url" {
  description = "URL to access the application"
  value       = var.domain_name != "" ? "https://${var.domain_name}" : "http://${aws_eip.retronium.public_ip}"
}

