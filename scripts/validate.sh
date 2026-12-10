#!/usr/bin/env bash
# validate.sh - run the same static checks as CI (skips tools that are not installed).
set -uo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
rc=0
run() { echo "==> $*"; "$@" || rc=1; }

if command -v shellcheck >/dev/null; then
  run shellcheck "$ROOT"/scripts/*.sh "$ROOT"/ansible/roles/*/files/*.sh
else echo "(shellcheck not installed - skipped)"; fi

if command -v ansible-playbook >/dev/null; then
  run ansible-playbook -i 'localhost,' "$ROOT/ansible/site.yml" --syntax-check
else echo "(ansible not installed - skipped)"; fi

if command -v terraform >/dev/null; then
  run terraform -chdir="$ROOT/terraform" fmt -check -recursive
  run terraform -chdir="$ROOT/terraform" init -backend=false -input=false
  run terraform -chdir="$ROOT/terraform" validate
else echo "(terraform not installed - skipped)"; fi

exit $rc
