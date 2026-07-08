#!/bin/bash
# ============================================================
# monitor.sh - Monitor alert Suricata secara live
# Jalankan dari DALAM EC2 (via SSH) di terminal terpisah.
#
# Cara pakai:
#   bash ~/monitor.sh
# ============================================================

EVE="/var/log/suricata/eve.json"

echo ""
echo "┌─────────────────────────────────────────────┐"
echo "│         SURICATA LIVE MONITOR               │"
echo "│  Menunggu serangan dari attacker...         │"
echo "│  Ctrl+C untuk berhenti                      │"
echo "└─────────────────────────────────────────────┘"
echo ""
echo "Waktu mulai: $(date)"
echo "──────────────────────────────────────────────"
echo ""

# Cara baca: tail -f membaca file baris per baris secara live.
# grep filter hanya baris yang mengandung "alert".
# python3 parsing JSON dan cetak dengan format yang mudah dibaca.
sudo tail -f "$EVE" | grep '"event_type":"alert"' | \
python3 -c "
import sys, json
for line in sys.stdin:
    try:
        d = json.loads(line)
        sig = d.get('alert', {}).get('signature', '')
        src = d.get('src_ip', '-')
        ts  = d.get('timestamp', '')[:19].replace('T',' ')

        # Tentukan kategori dan simbol
        if 'SCAN' in sig:
            label = '[SCAN]      '
            sym   = '!'
        elif 'BRUTE' in sig:
            label = '[BRUTE]     '
            sym   = '!!'
        elif 'SQLI' in sig:
            label = '[SQLI]      '
            sym   = '!!!'
        else:
            label = '[ALERT]     '
            sym   = '*'

        print(f'{sym} {ts}  {label}  {sig}  |  dari: {src}')
        sys.stdout.flush()
    except:
        pass
"
