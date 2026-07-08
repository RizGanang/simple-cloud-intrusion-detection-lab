# Automated Cloud Intrusion Detection Lab

Lab keamanan cloud yang sepenuhnya otomatis: infrastruktur AWS dibuat lewat Terraform, target sengaja dibuat rentan (DVWA), dipasang IDS (Suricata), diserang dengan skenario nyata (port scanning, brute force SSH, SQL injection) dari mesin attacker, lalu setiap serangan terdeteksi dan dianalisis otomatis lewat script Python yang menghasilkan laporan.

## Problem

Banyak demo security lab dilakukan manual dan tidak reproducible. Project ini membuktikan bahwa seluruh siklus *provision → attack → detect → report* bisa dijalankan ulang dalam hitungan menit, sangat penting saat bekerja dengan sumber daya cloud yang dibatasi waktu (AWS Academy Learner Lab, sesi 4 jam).

## Solution

- **Infrastructure as Code** (Terraform) — provisioning EC2 target sepenuhnya otomatis lewat `terraform apply`, lengkap dengan bootstrap script yang langsung menginstall DVWA + Suricata + CloudWatch Agent saat instance boot.
- **Realistic attack simulation** — nmap (recon), hydra (brute force SSH), sqlmap (SQL injection) dijalankan dari Ubuntu WSL, mensimulasikan serangan yang terjadi setiap hari di server Linux publik.
- **Automated detection** — Suricata IDS mendeteksi pola serangan secara real-time dengan custom rules, log dikirim ke CloudWatch Logs.
- **Automated analysis & reporting** — script Python (boto3) menarik log, mengklasifikasikan jenis serangan, dan menyusun laporan markdown otomatis.

## Architecture

```
Ubuntu WSL (attacker)
       │
       ├─ nmap      ──► Port Scanning
       ├─ hydra     ──► SSH Brute Force   ──► EC2 Target
       └─ sqlmap    ──► SQL Injection          │
                                               ├─ Suricata IDS (deteksi real-time)
                                               ├─ DVWA (target web rentan)
                                               └─ CloudWatch Agent
                                                       │
                                                  CloudWatch Logs
                                                       │
                                               Python + boto3
                                                       │
                                              attack-report.md
```

## Relevansi dengan Dunia Nyata

Ketiga serangan yang disimulasikan adalah serangan **paling umum** yang terjadi di server Linux yang terekspos ke internet:

| Serangan | Frekuensi di Dunia Nyata | Yang Disimulasikan |
|---|---|---|
| Port Scanning | Setiap server publik di-scan ratusan kali per hari | nmap scan port 1-1000 |
| SSH Brute Force | Bot otomatis mencoba password 24/7 ke port 22 manapun | hydra dengan wordlist password umum |
| SQL Injection | Masuk OWASP Top 10 sejak 2003, masih #3 sampai sekarang | sqlmap ke DVWA |

## Tech Stack

| Layer | Tools |
|---|---|
| Infrastructure | Terraform, AWS EC2, AWS CloudWatch Logs |
| Detection | Suricata IDS (open-source, dipakai di enterprise) |
| Vulnerable target | DVWA v2.3 (Damn Vulnerable Web Application) |
| Attack simulation | nmap, hydra, sqlmap |
| Analysis | Python 3, boto3 |

## Development Environment

| Item | Detail |
|---|---|
| OS | Ubuntu 24.04 LTS (WSL di Windows) |
| Cloud | AWS Academy Learner Lab (us-east-1) |
| IaC | Terraform |
| Language | Python 3 |
| Version Control | Git & GitHub |

## Repo Structure

```
terraform/
  ├── main.tf              # EC2, Security Group, Key Pair
  ├── variables.tf         # Region, instance type, dll
  ├── outputs.tf           # IP, SSH command, URL DVWA
  └── scripts/
      ├── bootstrap.sh          # Setup EC2 otomatis (DVWA + Suricata + CloudWatch)
      └── aws_credentials_setup.sh  # Helper setup credentials tiap sesi
attack-scripts/
  ├── attack.sh            # Script utama - jalankan dari WSL
  ├── monitor.sh           # Live monitor alert - jalankan di EC2
  └── verify.sh            # Verifikasi hasil deteksi - jalankan di EC2
analysis/
  ├── main.py              # Entry point pipeline analisis
  ├── fetch_logs.py        # Ambil log dari CloudWatch
  ├── parser.py            # Klasifikasi jenis serangan
  └── report_generator.py # Generate laporan markdown
docs/
  └── attack-report-sample.md  # Contoh laporan hasil
GUIDE.md                   # Panduan lengkap step-by-step
README.md
```

## Quick Start

```bash
# 1. Setup credentials (lakukan setiap sesi Learner Lab baru)
bash terraform/scripts/aws_credentials_setup.sh

# 2. Deploy infrastruktur
cd terraform
terraform init
terraform apply

# 3. Tunggu 5 menit, lalu akses
terraform output   # lihat IP, SSH command, URL DVWA

# 4. Buka 2 terminal:
#    Terminal 1 (EC2) - live monitor
ssh -i ~/.ssh/ids-lab-key ubuntu@<IP>
bash ~/monitor.sh

#    Terminal 2 (WSL) - jalankan serangan
cd attack-scripts
./attack.sh <IP>

# 5. Verifikasi deteksi (di EC2)
bash ~/verify.sh

# 6. Destroy setelah selesai
cd terraform && terraform destroy
```

## Sample Result

```
RINGKASAN ALERT
───────────────
  Total alert terdeteksi: 5

  Port Scanning    (SCAN)  : 1 alert
  SSH Brute Force  (BRUTE) : 1 alert
  SQL Injection    (SQLI)  : 3 alert

  [TERDETEKSI] Port Scanning
  [TERDETEKSI] SSH Brute Force
  [TERDETEKSI] SQL Injection

SSH LOGIN GAGAL (auth.log)
──────────────────────────
  Total percobaan SSH gagal: 11
```

Lihat [docs/attack-report-sample.md](./docs/attack-report-sample.md) untuk laporan lengkap.

## Disclaimer

Project ini dibuat untuk environment lab milik sendiri (AWS Academy Learner Lab). Security group sengaja dibuat terbuka sebagai bagian dari skenario edukasi. **Jangan** jalankan attack scripts ke target di luar infrastruktur milik sendiri.
