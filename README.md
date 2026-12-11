# Alma Secure Server: Linux Hardening, Monitoring and Backup Automation on AWS
A hands-on Cloud & DevOps project focused on Linux server security, infrastructure automation, monitoring, and backup. Built using Terraform, Ansible, Bash, AWS services, and GitHub Actions.

This repository contains infrastructure code, security-hardening playbooks, automation scripts, and CI validation workflows. AWS deployment is optional and has not been performed.


## What you get

| Area | Implementation |
|---|---|
| Infrastructure as Code | VPC, public subnet, Security Group (SSH from **your IP only**), EC2 with IMDSv2 and encrypted EBS, least-privilege IAM role |
| SSH hardening | Key-only login, no root login, MaxAuthTries 3, no forwarding, validated with `sshd -t` before restart |
| OS hardening | SELinux enforcing, firewalld (only 22/80/443), sysctl network hardening, password policy, unattended security updates, unused kernel modules disabled |
| Intrusion defence | fail2ban on SSH, auditd rules for identity/SSH/sudo changes |
| Web layer | Nginx with TLS 1.2/1.3, security headers, rate limiting, HTTP to HTTPS redirect |
| Monitoring | CloudWatch agent (memory, disk, logs), CloudWatch alarms, systemd-timer health script with SNS email alerts |
| Backup and recovery | Daily encrypted S3 backup (checksum + size verified), 30-day lifecycle, `restore_test.sh` |
| Verification | `audit_check.sh`: 34 CIS-style PASS/FAIL controls with a score, weekly timer, report saved to `reports/` |
| CI | GitHub Actions: ShellCheck, ansible-lint, Terraform validate, Gitleaks, Trivy |

Architecture and design decisions: [docs/architecture.md](docs/architecture.md)

## Prerequisites

1. A new **AWS account** with a budget alert set (Billing, Budgets, e.g. $5).
2. AWS credentials for a **non-root IAM user** with MFA, configured via `aws configure`.
3. Tools on your machine (Linux, macOS or WSL2): `terraform` 1.5+, `ansible` 2.15+, `aws` CLI v2, `ssh`.
4. An SSH key pair: `ssh-keygen -t ed25519`

## Quick start

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
# edit: admin_cidr (your public IP /32), alert_email, key paths

./scripts/deploy.sh
```

Then:
1. Open the confirmation email from AWS SNS and **confirm the subscription** (otherwise no alerts reach you).
2. Visit the `web_url` output (the certificate is self-signed, so the browser warns).
3. Read `reports/audit-<ip>.txt` for the hardening score.

## Demo and verification (take screenshots for your README/portfolio)

```bash
ssh -i ~/.ssh/id_ed25519 ec2-user@<ip>

sudo /usr/local/bin/audit_check.sh          # hardening score
sudo /usr/local/bin/health_check.sh         # one health check run
sudo systemctl start backup-to-s3.service   # run a backup now
sudo /usr/local/bin/restore_test.sh         # prove the backup restores
systemctl list-timers                       # health, backup, audit timers
sudo fail2ban-client status sshd            # banned IPs
sudo ausearch -k sshd_config                # audit trail for SSH config changes
```

Try these tests:
- Try `ssh root@<ip>` or a password login: both must be refused.
- Generate failed logins from a second machine: fail2ban bans it, and the health script emails you.
- `stress-ng --cpu 2 --timeout 900s` (install it first): CloudWatch CPU alarm emails you.
- Run `ansible-playbook site.yml` twice: the second run should report `changed=0` (idempotency).

## Staying free

- Set the Budget alert before `deploy.sh`. Check **Billing, Credits** weekly.
- Run `./scripts/destroy.sh` after each session (rebuild takes minutes).
- Do not join an AWS Organization on the Free plan: it ends your credits immediately.
- Free-plan eligible instance types differ by account/region. If `t3.micro` is rejected, check the Free Tier page and set `instance_type`.
- Public IPv4 addresses are billed hourly outside the free allowance; the credits cover it, but another reason to destroy when done.

## Project layout

```
terraform/        VPC, EC2, IAM, S3, SNS, alarms; writes ansible/inventory.ini
ansible/
  site.yml        main playbook
  roles/          hardening, firewall, auditd, nginx, monitoring, backup, security_audit
scripts/          deploy.sh, destroy.sh, validate.sh
docs/             architecture.md, resume-bullets.md
.github/workflows CI pipeline
```

## Known limitations (be honest about these in interviews)

- Self-signed TLS certificate; use Let's Encrypt (certbot) if you attach a domain.
- Single instance: no high availability. A production design would add an ALB and Auto Scaling.
- The CloudWatch agent RPM is installed with GPG verification disabled; verify its signature for production use.
- Kernel security updates need a reboot to take effect (`sudo needs-restarting -r`).
- SNS topic is unencrypted so CloudWatch alarms can publish without a custom KMS key.
- Trivy findings suppressed in `terraform/main.tf` (public web ports, S3 SSE-S3 instead of KMS, etc.) each carry a justification comment.

## Troubleshooting

| Problem | Fix |
|---|---|
| `UNREACHABLE` on first Ansible run | Wait a minute for the instance to boot; confirm `admin_cidr` matches your current IP (it changes on mobile/home networks) |
| Locked out of SSH | Update `admin_cidr` and `terraform apply`; SSH config is validated before restart so lock-outs are rare |
| No alert emails | Confirm the SNS subscription email; check spam |
| AMI not found | Confirm the region offers the AlmaLinux AMI, or search the AWS Marketplace listing from the AlmaLinux OS Foundation |
| nginx fails to start | `sudo nginx -t`, `sudo ausearch -m avc -ts recent` (SELinux denial) |
