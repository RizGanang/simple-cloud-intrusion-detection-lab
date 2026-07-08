#!/bin/bash
# ============================================================
# verify.sh - Verifikasi hasil deteksi setelah serangan
# Jalankan dari dalam EC2:
#   bash ~/verify.sh
# ============================================================

EVE="/var/log/suricata/eve.json"

echo ""
echo "┌─────────────────────────────────────────────┐"
echo "│      LAPORAN DETEKSI SURICATA IDS           │"
echo "│      $(date)       │"
echo "└─────────────────────────────────────────────┘"

# ── Status service ────────────────────────────────────────────
echo ""
echo "SERVICE STATUS"
echo "──────────────"
for svc in suricata apache2 mysql amazon-cloudwatch-agent; do
    STATUS=$(systemctl is-active $svc 2>/dev/null)
    [ "$STATUS" = "active" ] \
        && echo "  [OK]  $svc" \
        || echo "  [--]  $svc ($STATUS)"
done

# ── Total alert ───────────────────────────────────────────────
echo ""
echo "RINGKASAN ALERT"
echo "───────────────"

if [ ! -f "$EVE" ]; then
    echo "  File eve.json belum ada."
    echo "  Pastikan Suricata jalan dan ada traffic masuk."
else
    TOTAL=$(sudo grep -c '"event_type":"alert"' "$EVE" 2>/dev/null || echo 0)
    echo "  Total alert terdeteksi: $TOTAL"
    echo ""

    # Hitung per kategori - pakai grep biasa, tidak butuh jq
    SCAN=$(sudo grep '"event_type":"alert"' "$EVE" | grep -c '"SCAN' 2>/dev/null || echo 0)
    BRUTE=$(sudo grep '"event_type":"alert"' "$EVE" | grep -c '"BRUTE' 2>/dev/null || echo 0)
    SQLI=$(sudo grep '"event_type":"alert"' "$EVE" | grep -c '"SQLI' 2>/dev/null || echo 0)

    echo "  Port Scanning    (SCAN)  : $SCAN alert"
    echo "  SSH Brute Force  (BRUTE) : $BRUTE alert"
    echo "  SQL Injection    (SQLI)  : $SQLI alert"

    # Status tiap kategori
    echo ""
    echo "  Detail:"
    [ "$SCAN"  -gt 0 ] && echo "  [TERDETEKSI] Port Scanning" \
                       || echo "  [BELUM ADA]  Port Scanning  -- jalankan nmap dulu"
    [ "$BRUTE" -gt 0 ] && echo "  [TERDETEKSI] SSH Brute Force" \
                       || echo "  [BELUM ADA]  SSH Brute Force -- jalankan hydra dulu"
    [ "$SQLI"  -gt 0 ] && echo "  [TERDETEKSI] SQL Injection" \
                       || echo "  [BELUM ADA]  SQL Injection  -- jalankan sqlmap dulu"
fi

# ── 10 alert terbaru ──────────────────────────────────────────
echo ""
echo "10 ALERT TERBARU"
echo "────────────────"

if [ -f "$EVE" ] && [ "$TOTAL" -gt 0 ] 2>/dev/null; then
    sudo grep '"event_type":"alert"' "$EVE" | tail -10 | \
    python3 -c "
import sys, json
for line in sys.stdin:
    try:
        d = json.loads(line)
        sig = d.get('alert',{}).get('signature','-')
        src = d.get('src_ip','-')
        ts  = d.get('timestamp','')[:19].replace('T',' ')
        print(f'  {ts}  {sig}  <-- dari {src}')
    except: pass
"
else
    echo "  Belum ada alert. Jalankan attack.sh dari WSL dulu."
fi

# ── SSH brute force dari auth.log ────────────────────────────
echo ""
echo "SSH LOGIN GAGAL (auth.log)"
echo "──────────────────────────"
SSH_FAIL=$(sudo grep -c "Failed password" /var/log/auth.log 2>/dev/null || echo 0)
echo "  Total percobaan SSH gagal: $SSH_FAIL"

if [ "$SSH_FAIL" -gt 0 ]; then
    echo "  5 terbaru:"
    sudo grep "Failed password" /var/log/auth.log | tail -5 | \
        while read line; do echo "  >> $line"; done
fi

# ── SQL injection di Apache log ───────────────────────────────
echo ""
echo "REQUEST MENCURIGAKAN (Apache)"
echo "─────────────────────────────"
SUSP=$(sudo grep -c -i "union\|sqlmap\|select\|1=1" \
    /var/log/apache2/access.log 2>/dev/null || echo 0)
echo "  Request dengan pola SQL injection: $SUSP"

if [ "$SUSP" -gt 0 ]; then
    echo "  3 terbaru:"
    sudo grep -i "union\|sqlmap" /var/log/apache2/access.log | tail -3 | \
        while read line; do echo "  >> $line"; done
fi

# ── CloudWatch ────────────────────────────────────────────────
echo ""
echo "CLOUDWATCH LOG"
echo "──────────────"
CW=$(systemctl is-active amazon-cloudwatch-agent 2>/dev/null)
if [ "$CW" = "active" ]; then
    echo "  [OK] Log dikirim ke AWS CloudWatch:"
    echo "       - ids-lab-suricata (alert Suricata)"
    echo "       - ids-lab-auth     (SSH login)"
    echo "       - ids-lab-apache   (HTTP request)"
else
    echo "  [--] CloudWatch Agent tidak aktif"
    echo "       Jalankan: sudo systemctl restart amazon-cloudwatch-agent"
fi

echo ""
echo "──────────────────────────────────────────────"
echo "Selesai: $(date)"
echo ""
