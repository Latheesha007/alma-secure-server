#!/usr/bin/env bash
# audit_check.sh - CIS-style hardening check. Prints PASS/FAIL per control and a score.
# shellcheck disable=SC2329,SC1091  # check helpers are invoked indirectly via "$@"
# Exit code: 0 = all passed, 1 = at least one failed, 2 = not run as root.
set -uo pipefail
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin

[ "${EUID:-$(id -u)}" -eq 0 ] || { echo "Run as root (sudo)." >&2; exit 2; }

REPORT_DIR=/var/log/security-audit
mkdir -p "$REPORT_DIR"
REPORT="$REPORT_DIR/audit-$(date -u +%Y%m%d-%H%M%S).txt"

PASS=0
FAIL=0

check() {
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then
    printf '[ PASS ] %s\n' "$desc"; PASS=$((PASS + 1))
  else
    printf '[ FAIL ] %s\n' "$desc"; FAIL=$((FAIL + 1))
  fi
}

# ---------- helpers
sshd_opt()      { sshd -T 2>/dev/null | grep -qix "$1"; }
ssh_maxauth()   { [ "$(sshd -T | awk '/^maxauthtries/{print $2}')" -le 4 ]; }
sysctl_eq()     { [ "$(sysctl -n "$1" 2>/dev/null)" = "$2" ]; }
unit_active()   { systemctl is-active --quiet "$1"; }
unit_enabled()  { systemctl is-enabled --quiet "$1"; }
selinux_enf()   { [ "$(getenforce)" = "Enforcing" ]; }
shadow_perm()   { local p; p=$(stat -c %a /etc/shadow); (( (8#$p & 8#037) == 0 )); }
no_empty_pw()   { ! awk -F: '$2==""{f=1} END{exit f?0:1}' /etc/shadow; }
only_root_uid0(){ [ "$(awk -F: '$3==0{print $1}' /etc/passwd)" = "root" ]; }
pw_minlen()     { awk -F= '/^[[:space:]]*minlen/{gsub(/ /,"",$2); if ($2+0>=12) ok=1} END{exit !ok}' /etc/security/pwquality.conf; }
http_redirects(){ curl -sI --max-time 5 http://127.0.0.1 | grep -q ' 301'; }
module_off()    { modprobe -n -v "$1" 2>/dev/null | grep -q 'install /bin/false'; }
audit_loaded()  { auditctl -l 2>/dev/null | grep -q sshd_config; }
imdsv2_only()   { [ "$(curl -s -m 2 -o /dev/null -w '%{http_code}' http://169.254.169.254/latest/meta-data/)" = "401" ]; }
no_unexpected_ports() {
  local allowed="22 80 443" port
  [ -r /etc/default/health-check ] && allowed=$(grep -oP '^ALLOWED_PORTS="\K[^"]+' /etc/default/health-check || echo "$allowed")
  while read -r port; do
    [ -z "$port" ] && continue
    case " $allowed " in *" $port "*) ;; *) return 1 ;; esac
  done < <(ss -H -tln | awk '{print $4}' | grep -vE '^(127\.|\[?::1\]?:)' | sed 's/.*://' | sort -un)
  return 0
}

{
  echo "Security audit - $(hostname) - $(date -u '+%Y-%m-%d %H:%M:%SZ')"
  echo "OS: $(. /etc/os-release && echo "$PRETTY_NAME")"
  echo "----------------------------------------------------------------"

  echo "== SSH =="
  check "Root login disabled"                    sshd_opt "permitrootlogin no"
  check "Password authentication disabled"       sshd_opt "passwordauthentication no"
  check "Empty passwords not permitted"          sshd_opt "permitemptypasswords no"
  check "MaxAuthTries <= 4"                      ssh_maxauth
  check "X11 forwarding disabled"                sshd_opt "x11forwarding no"
  check "Login banner configured"                test -s /etc/issue.net

  echo "== Access control and services =="
  check "SELinux is enforcing"                   selinux_enf
  check "firewalld is active"                    unit_active firewalld
  check "fail2ban is active"                     unit_active fail2ban
  check "auditd is active"                       unit_active auditd
  check "Audit rules loaded"                     audit_loaded
  check "chronyd (time sync) is active"          unit_active chronyd
  check "Unattended security updates enabled"    unit_enabled dnf-automatic-install.timer

  echo "== Kernel and network =="
  check "SYN cookies enabled"                    sysctl_eq net.ipv4.tcp_syncookies 1
  check "Reverse path filtering on"              sysctl_eq net.ipv4.conf.all.rp_filter 1
  check "ICMP redirects not accepted"            sysctl_eq net.ipv4.conf.all.accept_redirects 0
  check "ICMP redirects not sent"                sysctl_eq net.ipv4.conf.all.send_redirects 0
  check "Source routing disabled"                sysctl_eq net.ipv4.conf.all.accept_source_route 0
  check "Martian packets logged"                 sysctl_eq net.ipv4.conf.all.log_martians 1
  check "ASLR fully enabled"                     sysctl_eq kernel.randomize_va_space 2
  check "Core dumps for SUID programs disabled"  sysctl_eq fs.suid_dumpable 0
  check "cramfs module disabled"                 module_off cramfs
  check "No unexpected listening TCP ports"      no_unexpected_ports

  echo "== Accounts and files =="
  check "/etc/shadow not group/world accessible" shadow_perm
  check "No accounts with empty passwords"       no_empty_pw
  check "Only root has UID 0"                    only_root_uid0
  check "Password minimum length >= 12"          pw_minlen

  echo "== Web server =="
  check "nginx server_tokens off"                grep -q 'server_tokens off' /etc/nginx/nginx.conf
  check "nginx allows only TLS 1.2/1.3"          grep -q 'ssl_protocols TLSv1.2 TLSv1.3' /etc/nginx/nginx.conf
  check "HTTP redirects to HTTPS"                http_redirects

  echo "== Operations =="
  check "Health-check timer enabled"             unit_enabled health-check.timer
  check "Backup timer enabled"                   unit_enabled backup-to-s3.timer
  check "CloudWatch agent active"                unit_active amazon-cloudwatch-agent
  check "IMDSv2 enforced (token required)"       imdsv2_only

  total=$((PASS + FAIL))
  score=$(( total > 0 ? PASS * 100 / total : 0 ))
  echo "----------------------------------------------------------------"
  echo "RESULT: ${PASS}/${total} checks passed (${score}%)"
} | tee "$REPORT"

# tee hides the pipeline's exit code; recompute from the report
grep -q '^\[ FAIL \]' "$REPORT" && exit 1
exit 0
