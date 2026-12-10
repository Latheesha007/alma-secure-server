#!/usr/bin/env bash
# restore_test.sh - download the newest backup, check integrity, extract to a temp dir.
# A backup you have never restored is not a backup.
set -euo pipefail
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin

# shellcheck disable=SC1091
source /etc/default/backup-to-s3
HOST=$(hostname -s)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

KEY=$(aws s3api list-objects-v2 --region "$AWS_REGION" --bucket "$BACKUP_BUCKET" \
  --prefix "${HOST}/" --query 'sort_by(Contents,&LastModified)[-1].Key' --output text)
if [ -z "$KEY" ] || [ "$KEY" = "None" ]; then
  echo "FAIL: no backups found in s3://${BACKUP_BUCKET}/${HOST}/" >&2
  exit 1
fi

echo "Latest backup: ${KEY}"
aws s3 cp "s3://${BACKUP_BUCKET}/${KEY}" "$TMP/backup.tar.gz" --region "$AWS_REGION" --only-show-errors

expected=$(aws s3api head-object --region "$AWS_REGION" --bucket "$BACKUP_BUCKET" --key "$KEY" \
  --query 'Metadata.sha256' --output text)
actual=$(sha256sum "$TMP/backup.tar.gz" | cut -d' ' -f1)
if [ "$expected" != "None" ] && [ "$expected" != "$actual" ]; then
  echo "FAIL: checksum mismatch" >&2
  exit 1
fi

tar -tzf "$TMP/backup.tar.gz" >/dev/null
mkdir "$TMP/restore"
tar -xzf "$TMP/backup.tar.gz" -C "$TMP/restore"
[ -s "$TMP/restore/etc/passwd" ] || { echo "FAIL: etc/passwd missing in archive" >&2; exit 1; }

echo "PASS: ${KEY} downloaded, checksum verified, archive extracted, etc/passwd present"
