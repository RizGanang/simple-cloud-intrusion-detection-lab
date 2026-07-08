"""
parser.py - Mengklasifikasikan jenis serangan dari isi pesan log mentah
(baik dari Suricata eve.json maupun auth.log).
"""

import json
import re
from collections import Counter


def classify_attack(raw_message: str) -> str:
    """Tentukan kategori serangan berdasarkan pola teks pada satu baris log."""
    msg = raw_message.lower()

    # Coba parse sebagai JSON dulu (format eve.json dari Suricata)
    try:
        data = json.loads(raw_message)
        alert = data.get("alert", {})
        signature = alert.get("signature", "").lower()
        if signature:
            if "scan" in signature:
                return "Port Scanning"
            if "sql" in signature or "injection" in signature:
                return "SQL Injection Attempt"
            if "brute" in signature or "ssh" in signature:
                return "Brute Force Attempt"
            if "exploit" in signature:
                return "Exploit Attempt"
            return f"Suricata Alert: {alert.get('signature', 'Unknown')}"
    except (json.JSONDecodeError, AttributeError):
        pass

    # Fallback: cek pola umum di auth.log atau teks biasa
    if "failed password" in msg:
        return "Brute Force SSH (auth.log)"
    if "invalid user" in msg:
        return "Brute Force - Invalid User"
    if re.search(r"(union select|or 1=1|drop table)", msg):
        return "SQL Injection Pattern"
    if "nmap" in msg or "scan" in msg:
        return "Port Scanning"

    return "Lainnya / Belum Terklasifikasi"


def extract_source_ip(raw_message: str) -> str | None:
    """Coba ekstrak IP sumber dari log (best effort)."""
    try:
        data = json.loads(raw_message)
        return data.get("src_ip")
    except (json.JSONDecodeError, AttributeError):
        pass

    match = re.search(r"from (\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3})", raw_message)
    return match.group(1) if match else None


def summarize_events(events: list[dict]) -> dict:
    """Hasilkan ringkasan: jumlah per jenis serangan + daftar IP sumber."""
    attack_counter = Counter()
    ip_counter = Counter()

    for event in events:
        message = event.get("message", "")
        attack_type = classify_attack(message)
        attack_counter[attack_type] += 1

        src_ip = extract_source_ip(message)
        if src_ip:
            ip_counter[src_ip] += 1

    return {
        "attack_summary": dict(attack_counter.most_common()),
        "source_ips": dict(ip_counter.most_common()),
        "total_events": len(events),
    }
