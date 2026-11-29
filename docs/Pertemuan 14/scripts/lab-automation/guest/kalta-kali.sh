#!/usr/bin/env bash
# =============================================================================
# KALTA FARM - Kali attacker/operator helper
# =============================================================================
# Run inside the Kali VM. It does not change the target; it only prepares the
# attack VM and prints the lab addresses.
#
#   sudo bash guest/kalta-kali.sh                 # check only
#   sudo bash guest/kalta-kali.sh --interface eth0 --ip 192.168.56.10/24
#
# The second form rewrites the active NetworkManager profile for that
# interface. Use the VM console, not an SSH session: changing the address can
# drop your connection.
# =============================================================================
set -Eeuo pipefail

IFACE=""
ADDRESS="192.168.56.10/24"
TARGET_IP="${TARGET_IP:-192.168.56.20}"
SOC_IP="${SOC_IP:-192.168.56.30}"
EVIDENCE_DIR="/root/kalta-kali-evidence"

log()  { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*"; }
die()  { printf '[%s] ERROR: %s\n' "$(date +%H:%M:%S)" "$*" >&2; exit 1; }

usage() {
    cat <<'EOF'
Usage:
  sudo bash guest/kalta-kali.sh [--interface eth0] [--ip 192.168.56.10/24]

Without --interface the script only prints the current network state.
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --interface|-i) IFACE="${2:?missing interface}"; shift 2 ;;
        --ip)           ADDRESS="${2:?missing address}"; shift 2 ;;
        --help|-h)      usage; exit 0 ;;
        *)              die "unknown option: $1" ;;
    esac
done

[[ "${EUID:-$(id -u)}" -eq 0 ]] || die "run with sudo"
command -v nmcli >/dev/null 2>&1 || die "nmcli not found; this helper expects Kali/NetworkManager"

mkdir -p "$EVIDENCE_DIR"
chmod 700 "$EVIDENCE_DIR"

log "interfaces"
ip -brief addr || true
echo
log "routes"
ip route || true
echo
log "active NetworkManager connections"
nmcli -t -f NAME,DEVICE,TYPE,STATE connection show --active || true
echo

if [[ -n "$IFACE" ]]; then
    if ! ip link show "$IFACE" >/dev/null 2>&1; then
        die "interface not found: $IFACE"
    fi
    CONN="$(nmcli -t -f NAME,DEVICE connection show --active | awk -F: -v i="$IFACE" '$2==i {print $1; exit}')"
    if [[ -z "$CONN" ]]; then
        # A profile can exist without being active (common after cloning).
        CONN="$(nmcli -t -f NAME,DEVICE connection show | awk -F: -v i="$IFACE" '$2==i {print $1; exit}')"
    fi
    [[ -n "$CONN" ]] || die "no NetworkManager profile for $IFACE; create one in nmtui/nmtui-edit"
    log "setting $CONN ($IFACE) to $ADDRESS (no gateway/DNS: host-only lab)"
    nmcli connection modify "$CONN" \
        ipv4.method manual \
        ipv4.addresses "$ADDRESS" \
        ipv4.gateway "" \
        ipv4.dns "" \
        ipv4.never-default yes
    nmcli connection up "$CONN"
    log "new address:"
    ip -brief addr show "$IFACE"
fi

# Tooling used in the Phase 2 attack plan. Missing packages are not fatal.
if command -v apt-get >/dev/null 2>&1; then
    log "installing/checking attack tooling (nmap, hydra, mosquitto, tcpdump, arp-scan)"
    apt-get update -y >/dev/null 2>&1 || true
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        nmap hydra mosquitto-clients tcpdump arp-scan curl jq openssl >/dev/null 2>&1 || \
        log "some tools could not be installed; check apt sources"
fi

cat > "$EVIDENCE_DIR/lab-addresses.txt" <<EOF
KALTA FARM lab - Kali helper
Generated: $(date -Is)
Kali:        $(ip -brief addr show scope global 2>/dev/null | tr '\n' ' ')
Target:      $TARGET_IP
Security Onion: $SOC_IP
EOF
chmod 600 "$EVIDENCE_DIR/lab-addresses.txt"
log "written: $EVIDENCE_DIR/lab-addresses.txt"

cat <<EOF

Next checks:
  ping -c 2 $TARGET_IP
  ping -c 2 $SOC_IP
  nmap -sT -Pn -p 22,80,443,1883,8080,8883,5432 $TARGET_IP
  curl -k https://$TARGET_IP/health

The target is expected to expose only 22, 80, 443, and 8883 after hardening.
EOF
