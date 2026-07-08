"""
report_generator.py - Menyusun laporan markdown dari hasil ringkasan log,
siap dipakai sebagai bukti hasil deteksi di README / portofolio.
"""

from datetime import datetime


def generate_report(summary_per_group: dict, output_path: str = "../docs/attack-report.md") -> None:
    """
    summary_per_group: dict {log_group_name: summary_dict}
    summary_dict dihasilkan dari parser.summarize_events()
    """
    lines = []
    lines.append("# Attack Detection Report")
    lines.append("")
    lines.append(f"Dibuat otomatis pada: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}")
    lines.append("")

    grand_total = 0

    for log_group, summary in summary_per_group.items():
        lines.append(f"## Log group: `{log_group}`")
        lines.append("")
        lines.append(f"Total event: **{summary['total_events']}**")
        lines.append("")

        if summary["attack_summary"]:
            lines.append("| Jenis serangan | Jumlah kejadian |")
            lines.append("|---|---|")
            for attack_type, count in summary["attack_summary"].items():
                lines.append(f"| {attack_type} | {count} |")
            lines.append("")

        if summary["source_ips"]:
            lines.append("**Top IP sumber serangan:**")
            lines.append("")
            for ip, count in list(summary["source_ips"].items())[:5]:
                lines.append(f"- `{ip}` — {count} kejadian")
            lines.append("")

        grand_total += summary["total_events"]

    lines.append("---")
    lines.append(f"**Total keseluruhan event terdeteksi: {grand_total}**")
    lines.append("")

    report_text = "\n".join(lines)

    with open(output_path, "w") as f:
        f.write(report_text)

    print(f"[+] Report berhasil ditulis ke {output_path}")
    print("\n--- Preview ---\n")
    print(report_text)


if __name__ == "__main__":
    # Contoh data dummy untuk testing manual tanpa perlu koneksi AWS
    dummy_summary = {
        "ids-lab-suricata-logs": {
            "total_events": 53,
            "attack_summary": {
                "Port Scanning": 30,
                "SQL Injection Attempt": 12,
                "Brute Force Attempt": 11,
            },
            "source_ips": {"203.0.113.45": 53},
        }
    }
    generate_report(dummy_summary, output_path="./attack-report-sample.md")
