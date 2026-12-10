#!/usr/bin/env bash
# destroy.sh - tear everything down so nothing keeps costing credits.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
read -r -p "Destroy ALL resources (including the backup bucket)? Type 'yes': " answer
[ "$answer" = "yes" ] || { echo "Aborted."; exit 1; }
terraform -chdir="$ROOT/terraform" destroy -input=false -auto-approve
rm -f "$ROOT/ansible/inventory.ini"
echo "Destroyed. Check the AWS Billing console to confirm nothing is left running."
