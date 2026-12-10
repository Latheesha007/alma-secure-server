# Resume material (fill in YOUR real numbers after running the project)

## Project title
Automated Linux Server Hardening, Monitoring and Backup on AWS (AlmaLinux)

## Bullets (edit the [brackets] with measured values)
- Provisioned a secure AWS environment (VPC, EC2, IAM, S3, SNS, CloudWatch) with **Terraform**, rebuilding the full stack in [N] minutes with a single command.
- Automated **CIS-style hardening** of AlmaLinux 9 with **Ansible** (SSH key-only access, SELinux enforcing, firewalld, fail2ban, auditd, sysctl tuning), passing [X/Y] custom audit checks.
- Built **Bash** health-check and audit scripts running on **systemd timers**, sending **SNS** alerts for CPU, memory, disk, failed SSH logins and unexpected open ports.
- Implemented encrypted, versioned **S3 backups** with lifecycle rules and a restore-test script that validates checksum and integrity.
- Configured **CloudWatch agent** for memory/disk metrics and centralised security, audit and Nginx logs; created alarms for CPU, status checks and memory.
- Added **GitHub Actions** CI with ShellCheck, ansible-lint, Terraform validate, Gitleaks and Trivy scans.

## Skills keywords to add under Technical Skills
Linux (AlmaLinux/RHEL), Bash scripting, systemd, SELinux, firewalld, fail2ban, auditd, Nginx, TLS,
Terraform, Ansible, GitHub Actions, CI/CD, AWS (EC2, VPC, IAM, S3, SNS, CloudWatch), Trivy, Gitleaks, ShellCheck, Git

## Questions you should be able to answer
1. Why does your sshd drop-in start with `00-`?
2. What does SELinux enforcing protect, and how do you debug a denial (`ausearch -m avc`, `sealert`)?
3. How does fail2ban decide to ban an IP, and how do you unban one?
4. Why is IMDSv2 safer than IMDSv1?
5. Why a restore test, not just a backup job?
6. Which parts of this are idempotent, and how did you check?
