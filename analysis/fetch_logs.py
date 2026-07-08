"""
fetch_logs.py - Mengambil log dari CloudWatch Logs (log group Suricata & auth.log)
yang dikirim oleh EC2 target lewat CloudWatch Agent.

Pastikan AWS CLI / boto3 sudah punya kredensial Learner Lab yang masih aktif
(cek dengan: aws sts get-caller-identity)
"""

import boto3
from datetime import datetime, timedelta

REGION = "us-east-1"
LOG_GROUPS = ["ids-lab-suricata-logs", "ids-lab-auth-logs"]


def get_recent_events(log_group: str, minutes: int = 60) -> list[dict]:
    """Ambil semua log event dari N menit terakhir pada satu log group."""
    client = boto3.client("logs", region_name=REGION)

    end_time = int(datetime.now().timestamp() * 1000)
    start_time = int((datetime.now() - timedelta(minutes=minutes)).timestamp() * 1000)

    events = []
    next_token = None

    while True:
        kwargs = {
            "logGroupName": log_group,
            "startTime": start_time,
            "endTime": end_time,
        }
        if next_token:
            kwargs["nextToken"] = next_token

        response = client.filter_log_events(**kwargs)
        events.extend(response.get("events", []))

        next_token = response.get("nextToken")
        if not next_token:
            break

    return events


def fetch_all_logs(minutes: int = 60) -> dict[str, list[dict]]:
    """Ambil log dari semua log group yang relevan untuk lab ini."""
    all_logs = {}
    for group in LOG_GROUPS:
        try:
            all_logs[group] = get_recent_events(group, minutes)
            print(f"[+] {group}: {len(all_logs[group])} event ditemukan")
        except Exception as e:
            print(f"[!] Gagal ambil log dari {group}: {e}")
            all_logs[group] = []
    return all_logs


if __name__ == "__main__":
    logs = fetch_all_logs(minutes=120)
    total = sum(len(v) for v in logs.values())
    print(f"\nTotal {total} log event berhasil diambil dari {len(LOG_GROUPS)} log group.")
