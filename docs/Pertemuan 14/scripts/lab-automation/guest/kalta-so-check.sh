#!/usr/bin/env bash
# =============================================================================
# KALTA FARM - Security Onion read-only check
# =============================================================================
# Run inside the Security Onion VM. This deliberately does not change the SO
# network configuration: SO 2.4 and the older 16.04 appliance use different
# setup tools, and breaking the management interface mid-lab is expensive.
#
#   sudo bash guest/kalta-so-check.sh
#
# Capture the output as the SO evidence for the week-9 logbook.
# =============================================================================
set -Eeuo pipefail

TARGET_IP="${TARGET_IP:-192.168.56.20}"
KALI_IP="${KALI_IP:-192.168.56.10}"
OUT_DIR="${OUT_DIR:-/root/kalta-so-evidence}"
STAMP="$(date +%Y%m%d-%H%M%S)"

log() { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*"; }
die() { printf '[%s] ERROR: %s\n' "$(date +%H:%M:%S)" "$*" >&2; exit 1; }

[[ "${EUID:-$(id -u)}" -eq 0 ]] || die "run with sudo"
mkdir -p "$OUT_DIR"
chmod 700 "$OUT_DIR"

report="$OUT_DIR/so-check-$STAMP.txt"
{
    echo "KALTA FARM - Security Onion check"
    echo "Generated: $(date -Is)"
    echo "Hostname: $(hostname)"
    echo
    echo "=== OS ==="
    cat /etc/os-release 2>/dev/null || true
    echo
    echo "=== VERSION / STATUS ==="
    if command -v so-version >/dev/null 2>&1; then so-version 2>&1 || true; fi
    if command -v so-status >/dev/null 2>&1; then so-status 2>&1 || true; fi
    if command -v salt-call >/dev/null 2>&1; then
        echo
        echo "=== SALT ==="
        salt-call --local grains.get osfinger 2>&1 || true
    fi
    echo
    echo "=== INTERFACES ==="
    ip -brief addr 2>&1 || true
    echo
    echo "=== ROUTES ==="
    ip route 2>&1 || true
    echo
    echo "=== LISTENERS ==="
    ss -tulpn 2>&1 || true
    echo
    echo "=== CAPTURE INTERFACES ==="
    if command -v tcpdump >/dev/null 2>&1; then tcpdump -D 2>&1 || true; fi
    echo
    echo "=== CONNECTIVITY ==="
    ping -c 2 -W 2 "$TARGET_IP" 2>&1 || true
    ping -c 2 -W 2 "$KALI_IP" 2>&1 || true
    echo
    echo "=== SO SERVICES (best effort) ==="
    systemctl --no-pager --failed 2>&1 || true
    systemctl is-active elasticsearch logstash kibana suricata zeek 2>&1 || true
} | tee "$report"

chmod 600 "$report"
log "saved: $report"
cat <<EOF

Manual SO checks to record:
  1. Which interface is the monitoring/promiscuous NIC?
     (The host-side config sets nic2 promisc=allow-all.)
  2. Does the SO management UI open at https://192.168.56.30/ ?
  3. Is there a "KALTA" sensor/interface in the SO grid?
  4. Can SO see target traffic? Generate one ping/curl from Kali, then search
     the SO dashboard for 192.168.56.20.

Do not run generic hardening scripts on SO. SO is an appliance; use its own
firewall/setup controls and snapshot it before any change.
EOF
