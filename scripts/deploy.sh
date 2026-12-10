#!/usr/bin/env bash
# deploy.sh - build the AWS infrastructure with Terraform, then configure it with Ansible.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)

for tool in terraform ansible-playbook ansible-galaxy aws; do
  command -v "$tool" >/dev/null || { echo "Missing required tool: $tool" >&2; exit 1; }
done
[ -f "$ROOT/terraform/terraform.tfvars" ] || {
  echo "Create terraform/terraform.tfvars first (copy terraform.tfvars.example)." >&2; exit 1; }

echo "==> Terraform: provisioning infrastructure"
terraform -chdir="$ROOT/terraform" init -input=false
terraform -chdir="$ROOT/terraform" apply -input=false -auto-approve

echo "==> Ansible: installing collections"
ansible-galaxy collection install -r "$ROOT/ansible/requirements.yml"

echo "==> Ansible: waiting for SSH"
(cd "$ROOT/ansible" && ansible alma -m ansible.builtin.wait_for_connection -a "timeout=300")

echo "==> Ansible: hardening, monitoring and backups"
(cd "$ROOT/ansible" && ansible-playbook site.yml)

echo
terraform -chdir="$ROOT/terraform" output
echo "Audit report saved in reports/. Confirm the SNS subscription email so alerts reach you."
