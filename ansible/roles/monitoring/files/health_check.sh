#!/usr/bin/env bash
# health_check.sh - lightweight host health + security check.
# Sends an SNS alert when a threshold is crossed (with a cooldown to avoid spam).
set -uo pipefail
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin

CONFIG=/etc/default/health-check
# shellcheck disable=SC1090
[ -r "$CONFIG" ] && source "$CONFIG"

: "${AWS_REGION:=ap-south-1}"
: "${SNS_TOPIC_ARN:=}"
: "${CPU_PCT_MAX:=85}"
: "${MEM_PCT_MAX:=85}"
: "${DISK_PCT_MAX:=80}"
: "${FAILED_SSH_MAX:=10}"
: "${ALLOWED_PORTS:=22 80 443}"
: "${ALERT_COOLDOWN:=3600}"
STATE_DIR=${STATE_DIRECTORY:-/var/lib/health-check}
mkdir -p "$STATE_DIR"

HOST=$(hostname -s)
alerts=()

# --- CPU: 1-minute load average as % of core count
cores=$(nproc)
load1=$(awk '{print $1}' /proc/loadavg)
cpu_pct=$(awk -v l="$load1" -v c="$cores" 'BEGIN{printf "%d", (l/c)*100}')
[ "$cpu_pct" -gt "$CPU_PCT_MAX" ] && alerts+=("CPU load ${cpu_pct}% (limit ${CPU_PCT_MAX}%)")

# --- Memory
mem_pct=$(free | awk '/^Mem:/{printf "%d", ($3/$2)*100}')
[ "$mem_pct" -gt "$MEM_PCT_MAX" ] && alerts+=("Memory ${mem_pct}% (limit ${MEM_PCT_MAX}%)")

# --- Disk (root filesystem)
disk_pct=$(df --output=pcent / | tail -1 | tr -dc '0-9')
[ "$disk_pct" -gt "$DISK_PCT_MAX" ] && alerts+=("Disk / ${disk_pct}% (limit ${DISK_PCT_MAX}%)")

# --- Failed SSH attempts in the last 5 minutes
failed_ssh=$(journalctl -t sshd --since "-5min" --no-pager -q 2>/dev/null \
  | grep -Eci 'invalid user|authentication failure|failed (password|publickey)|no matching|connection closed by authenticating user')
[ "${failed_ssh:-0}" -gt "$FAILED_SSH_MAX" ] && alerts+=("${failed_ssh} failed SSH attempts in 5 min (limit ${FAILED_SSH_MAX})")

# --- Failed systemd units
failed_units=$(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | paste -sd, -)
[ -n "$failed_units" ] && alerts+=("Failed systemd units: ${failed_units}")

# --- Unexpected listening ports (non-loopback)
unexpected=""
while read -r port; do
  [ -z "$port" ] && continue
  case " $ALLOWED_PORTS " in *" $port "*) ;; *) unexpected+="$port " ;; esac
done < <(ss -H -tln 2>/dev/null | awk '{print $4}' | grep -vE '^(127\.|\[?::1\]?:)' | sed 's/.*://' | sort -un)
[ -n "$unexpected" ] && alerts+=("Unexpected listening TCP ports: ${unexpected}")

# --- Web service
if systemctl is-enabled --quiet nginx 2>/dev/null; then
  curl -fsk --max-time 5 https://127.0.0.1/health >/dev/null 2>&1 || alerts+=("Nginx /health check failed")
fi

summary="host=${HOST} cpu=${cpu_pct}% mem=${mem_pct}% disk=${disk_pct}% failed_ssh_5m=${failed_ssh:-0} alerts=${#alerts[@]}"

if [ "${#alerts[@]}" -eq 0 ]; then
  echo "OK ${summary}"
  rm -f "$STATE_DIR/last_alert"
  exit 0
fi

message="Host ${HOST} needs attention:"$'\n'
for a in "${alerts[@]}"; do message+="- ${a}"$'\n'; done
echo "ALERT ${summary}"
echo "$message"

# --- Cooldown: don't resend the same alert within ALERT_COOLDOWN seconds
hash=$(printf '%s' "$message" | sha256sum | cut -d' ' -f1)
now=$(date +%s)
if [ -r "$STATE_DIR/last_alert" ]; then
  read -r last_hash last_time < "$STATE_DIR/last_alert"
  if [ "$last_hash" = "$hash" ] && [ $((now - last_time)) -lt "$ALERT_COOLDOWN" ]; then
    echo "Same alert already sent recently; skipping SNS."
    exit 0
  fi
fi

if [ -n "$SNS_TOPIC_ARN" ]; then
  if aws sns publish --region "$AWS_REGION" --topic-arn "$SNS_TOPIC_ARN" \
       --subject "[ALERT] ${HOST} health check" --message "$message" >/dev/null; then
    echo "$hash $now" > "$STATE_DIR/last_alert"
  else
    echo "Failed to publish SNS alert" >&2
  fi
fi
exit 0
