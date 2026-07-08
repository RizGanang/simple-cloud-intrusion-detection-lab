#!/bin/bash
# recon.sh - Tahap 1: Reconnaissance menggunakan nmap
# Jalankan dari Arch Linux: ./recon.sh <TARGET_IP>
# Install: sudo pacman -S nmap

if [ -z "$1" ]; then
  echo "Penggunaan: ./recon.sh <TARGET_IP>"
  echo "Contoh   : ./recon.sh 54.123.45.67"
  exit 1
fi

TARGET=$1
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
OUTDIR="../docs/screenshots"
mkdir -p "$OUTDIR"

echo "========================================"
echo " PHASE 1: RECONNAISSANCE"
echo " Target : $TARGET"
echo " Waktu  : $(date)"
echo "========================================"

echo ""
echo "[1/4] Quick scan - top 1000 ports..."
nmap -T4 "$TARGET" | tee "${OUTDIR}/recon_quick_${TIMESTAMP}.txt"

echo ""
echo "[2/4] Service & version detection (port 22, 80)..."
nmap -sV -p 22,80 "$TARGET" | tee "${OUTDIR}/recon_service_${TIMESTAMP}.txt"

echo ""
echo "[3/4] Script scan - cek vulnerabilities umum..."
nmap -sC -p 22,80 "$TARGET" | tee "${OUTDIR}/recon_script_${TIMESTAMP}.txt"

echo ""
echo "[4/4] HTTP enumeration (butuh root untuk OS detection dilewati)..."
nmap -p 80 --script http-enum "$TARGET" | tee "${OUTDIR}/recon_http_${TIMESTAMP}.txt"

echo ""
echo "========================================"
echo " Recon selesai."
echo " Hasil disimpan di: $OUTDIR"
echo " Cek Suricata di EC2:"
echo "   ssh -i ~/.ssh/ids-lab-key ubuntu@$TARGET"
echo "   sudo tail -f /var/log/suricata/eve.json | jq 'select(.event_type==\"alert\")'"
echo "========================================"
