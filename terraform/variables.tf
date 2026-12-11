variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Prefix used for resource names and tags"
  type        = string
  default     = "alma-secure-server"
}

variable "instance_type" {
  description = "EC2 instance type (check which types your Free Tier plan allows)"
  type        = string
  default     = "t3.micro"
}

variable "root_volume_gb" {
  description = "Root EBS volume size in GB"
  type        = number
  default     = 20
}

variable "admin_cidr" {
  description = "Your public IP in CIDR form, e.g. 203.0.113.10/32. Only this range can SSH in."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && var.admin_cidr != "0.0.0.0/0"
    error_message = "admin_cidr must be a valid CIDR and must not be 0.0.0.0/0."
  }
}

variable "alert_email" {
  description = "Email address that receives SNS alerts (you must confirm the subscription)"
  type        = string
}

variable "public_key_path" {
  description = "Path to your SSH public key"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "private_key_path" {
  description = "Path to your SSH private key (written into the Ansible inventory)"
  type        = string
  default     = "~/.ssh/id_ed25519"
}
variable "key_pair_name" {
  description = "Existing AWS EC2 key pair name"
  type        = string
  default     = "web server - key"
}
variable "backup_retention_days" {
  description = "Days before backup objects expire in S3"
  type        = number
  default     = 30
}
