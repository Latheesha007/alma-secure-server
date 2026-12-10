# Architecture

```
 Your laptop                         AWS (single region, free-tier friendly)
 ┌──────────────┐   terraform apply   ┌──────────────────────────────────────────┐
 │ Terraform    │ ──────────────────▶ │ VPC ─ public subnet ─ IGW                │
 │ Ansible      │                     │   └─ EC2 AlmaLinux 9 (t3.micro, IMDSv2,  │
 │              │   ssh (admin IP)    │      encrypted EBS, least-priv IAM role) │
 │              │ ──────────────────▶ │        │                                 │
 └──────────────┘                     │        ├─▶ CloudWatch metrics + logs     │
                                      │        ├─▶ S3 (versioned, SSE, lifecycle)│
   Internet ── 80/443 ──────────────▶ │        └─▶ SNS ──▶ your email            │
                                      │  CloudWatch alarms (CPU, status, memory) │
                                      └──────────────────────────────────────────┘
```

## What each layer does

| Layer | Tool | Result |
|---|---|---|
| Infrastructure | Terraform | VPC, subnet, SG (SSH only from your IP), EC2, IAM role, S3, SNS, alarms |
| Hardening | Ansible `hardening`, `firewall`, `auditd` | SSH key-only, SELinux enforcing, firewalld, fail2ban, sysctl, auditd, auto security updates |
| Web | Ansible `nginx` | TLS 1.2/1.3, security headers, rate limiting, HTTP to HTTPS redirect |
| Monitoring | Ansible `monitoring` | CloudWatch agent, systemd-timer health check, SNS alerts with cooldown |
| Recovery | Ansible `backup` | Daily tar.gz to S3 (SSE, checksum, size check) + `restore_test.sh` |
| Verification | Ansible `security_audit` | 34 PASS/FAIL controls, weekly report, saved to `reports/` |
| CI | GitHub Actions | ShellCheck, ansible-lint, terraform validate, Gitleaks, Trivy |

## Design decisions (good interview answers)

- **No ALB / NAT gateway / EKS:** they bill hourly; one instance keeps the project inside the free credits.
- **SSH stays on port 22:** exposure is limited by the Security Group (your IP only), key-only auth, and fail2ban. Changing the port adds SELinux and firewall complexity and a lock-out risk for little real gain.
- **`00-hardening.conf` drop-in:** sshd uses the first value it reads, so the `00-` prefix beats cloud-init's `50-` file.
- **`sshd -t` before restart:** validates config so a typo can't lock you out.
- **IMDSv2 required:** blocks SSRF-style credential theft from the metadata service.
- **Least-privilege IAM:** the instance can only read/write one bucket and publish to one topic.
- **Health check via systemd timer:** logs go to the journal; alerts have a cooldown so one incident is one email.
- **Backups verified:** size check on upload, checksum and extraction check in `restore_test.sh`.
