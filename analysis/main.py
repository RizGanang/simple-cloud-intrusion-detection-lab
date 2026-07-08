"""
main.py - Entry point: jalankan seluruh pipeline analisis dalam satu perintah.

Penggunaan:
    python main.py

Pastikan kredensial AWS Learner Lab masih aktif sebelum menjalankan ini.
"""

from fetch_logs import fetch_all_logs
from parser import summarize_events
from report_generator import generate_report


def main():
    print("[*] Mengambil log dari CloudWatch...")
    raw_logs = fetch_all_logs(minutes=180)

    print("\n[*] Menganalisis dan mengklasifikasikan pola serangan...")
    summary_per_group = {
        group: summarize_events(events) for group, events in raw_logs.items()
    }

    print("\n[*] Menyusun laporan...")
    generate_report(summary_per_group, output_path="../docs/attack-report.md")

    print("\n[+] Selesai. Laporan tersimpan di docs/attack-report.md")


if __name__ == "__main__":
    main()
