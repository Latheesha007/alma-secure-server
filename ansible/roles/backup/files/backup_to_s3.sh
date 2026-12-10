#!/usr/bin/env bash
# backup_to_s3.sh - tar + gzip important paths, upload to S3 (SSE), verify size, prune local copies.
set -euo pipefail
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin

# shellcheck disable=SC1091
source /etc/default/backup-to-s3
: "${LOCAL_RETENTION_DAYS:=3}"

HOST=$(hostname -s)
TS=$(date -u +%Y%m%dT%H%M%SZ)
DEST_DIR=/var/backups/s3
ARCHIVE="${DEST_DIR}/${HOST}-${TS}.tar.gz"
KEY="${HOST}/$(basename "$ARCHIVE")"

notify_failure() {
  echo "Backup FAILED (exit code $1)" >&2
  if [ -n "${SNS_TOPIC_ARN:-}" ]; then
    aws sns publish --region "$AWS_REGION" --topic-arn "$SNS_TOPIC_ARN" \
      --subject "[ALERT] ${HOST} backup failed" \
      --message "backup_to_s3.sh failed with exit code $1 at ${TS}" >/dev/null 2>&1 || true
  fi
}
trap 'notify_failure $?' ERR

umask 077
mkdir -p "$DEST_DIR"

read -r -a paths <<< "$BACKUP_PATHS"
echo "Archiving: ${paths[*]}"
# --warning=no-file-changed: live log/config files may change while archiving
tar --warning=no-file-changed -czf "$ARCHIVE" "${paths[@]}" || [ $? -eq 1 ]

local_size=$(stat -c %s "$ARCHIVE")
sha=$(sha256sum "$ARCHIVE" | cut -d' ' -f1)

echo "Uploading to s3://${BACKUP_BUCKET}/${KEY}"
aws s3 cp "$ARCHIVE" "s3://${BACKUP_BUCKET}/${KEY}" \
  --region "$AWS_REGION" --sse AES256 --metadata "sha256=${sha}" --only-show-errors

remote_size=$(aws s3api head-object --region "$AWS_REGION" --bucket "$BACKUP_BUCKET" \
  --key "$KEY" --query ContentLength --output text)
if [ "$local_size" != "$remote_size" ]; then
  echo "Size mismatch: local=${local_size} remote=${remote_size}" >&2
  false
fi

find "$DEST_DIR" -name '*.tar.gz' -mtime "+${LOCAL_RETENTION_DAYS}" -delete
echo "Backup OK: ${KEY} (${local_size} bytes, sha256=${sha})"
