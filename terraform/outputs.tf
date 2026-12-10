output "instance_public_ip" {
  description = "Public IP of the AlmaLinux server"
  value       = aws_instance.server.public_ip
}

output "ssh_command" {
  description = "Command to SSH into the server"
  value       = "ssh -i ${pathexpand(var.private_key_path)} ec2-user@${aws_instance.server.public_ip}"
}

output "web_url" {
  description = "HTTPS URL (self-signed certificate)"
  value       = "https://${aws_instance.server.public_ip}"
}

output "backup_bucket" {
  description = "S3 bucket that stores backups"
  value       = aws_s3_bucket.backup.id
}

output "sns_topic_arn" {
  description = "SNS topic used for alerts"
  value       = aws_sns_topic.alerts.arn
}
