#!/bin/bash
# verify_detection.sh - Cek apakah serangan berhasil terdeteksi di EC2
# Jalankan dari EC2 (bukan laptop), lewat SSH:
#   ssh -i ~/.ssh/ids-lab-key ubuntu@<TARGET_IP>
#   bash verify_detection.sh

echo "========================================"
echo " VERIFIKASI DETEKSI SURICATA"
echo " Waktu: $(date)"
echo "========================================"

echo ""
echo "[1] Status service:"
echo "  Suricata : $(systemctl is-active suricata)"
echo "  Apache   : $(systemctl is-active apache2)"
echo "  MySQL    : $(systemctl is-active mysql)"
echo "  CW Agent : $(systemctl is-active amazon-cloudwatch-agent 2>/dev/null || echo 'N/A')"

echo ""
echo "[2] Alert Suricata terbaru (30 menit terakhir):"
if [ -f /var/log/suricata/eve.json ]; then
    # Filter hanya event alert, ambil 20 terbaru
    sudo tail -200 /var/log/suricata/eve.json \
      | jq -r 'select(.event_type=="alert") | "[\(.timestamp)] \(.alert.signature) | src:\(.src_ip)"' \
      2>/dev/null | tail -20 || echo "  Tidak ada alert atau jq tidak tersedia"
else
    echo "  File eve.json belum ada (Suricata mungkin belum mendeteksi traffic)"
fi

echo ""
echo "[3] Percobaan login SSH gagal (dari auth.log):"
sudo grep "Failed password" /var/log/auth.log 2>/dev/null | tail -10 \
  || echo "  Tidak ada"

echo ""
echo "[4] Request sqlmap di Apache log:"
sudo grep -i "sqlmap" /var/log/apache2/access.log 2>/dev/null | tail -5 \
  || echo "  Tidak ada"

echo ""
echo "[5] Statistik alert per kategori:"
if [ -f /var/log/suricata/eve.json ]; then
    sudo cat /var/log/suricata/eve.json \
      | jq -r 'select(.event_type=="alert") | .alert.signature' 2>/dev/null \
      | sort | uniq -c | sort -rn | head -10 \
      || echo "  Tidak ada data"
fi

echo ""
echo "========================================"
