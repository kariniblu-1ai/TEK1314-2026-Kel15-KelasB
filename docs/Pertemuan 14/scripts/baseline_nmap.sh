#!/usr/bin/env bash
# Baseline / verification nmap scan for the IoT SOC lab.
#
# Usage:
#   ./scripts/baseline_nmap.sh before
#   ./scripts/baseline_nmap.sh after
#   TARGET=192.168.56.20 ./scripts/baseline_nmap.sh before
#
# Safety: refuses to scan anything outside 192.168.56.0/24.

set -euo pipefail

LAB_PREFIX="${LAB_PREFIX:-192.168.56.}"
TARGET="${TARGET:-192.168.56.20}"
LABEL="${1:-before}"
OUT_DIR="${OUT_DIR:-docs/blueteam/evidence}"

case "$TARGET" in
  "${LAB_PREFIX}"*) ;;
  *)
    echo "REFUSED: target '$TARGET' is outside the lab subnet (${LAB_PREFIX}0/24)." >&2
    echo "This script is for the isolated PBL lab only." >&2
    exit 1
    ;;
esac

if ! command -v nmap >/dev/null 2>&1; then
  echo "ERROR: nmap not found. Install it first (sudo apt install nmap)." >&2
  exit 1
fi

mkdir -p "$OUT_DIR"

echo "[*] Target : $TARGET"
echo "[*] Label  : $LABEL"
echo "[*] Output : $OUT_DIR/nmap_$LABEL.{nmap,gnmap,xml}"
echo "[*] Note   : -O may require sudo; run with sudo if OS detection fails."
echo

# -sS needs root; fall back to -sT automatically if not root.
if [ "$(id -u)" -eq 0 ]; then
  SCAN="-sS"
else
  SCAN="-sT"
  echo "[!] Not root: using TCP connect scan (-sT) instead of SYN scan (-sS)."
fi

nmap $SCAN -sV -O -p- --min-rate 1000 \
  -oA "$OUT_DIR/nmap_$LABEL" "$TARGET"

echo
echo "[+] Done. Quick summary:"
grep -E '^[0-9]+/tcp' "$OUT_DIR/nmap_$LABEL.nmap" || true
echo
echo "[+] Next: compare with the other label, e.g."
echo "    diff <(grep '^[0-9]' $OUT_DIR/nmap_before.nmap) <(grep '^[0-9]' $OUT_DIR/nmap_after.nmap)"
