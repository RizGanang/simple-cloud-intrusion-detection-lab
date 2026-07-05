# Automated Cloud Intrusion Detection Lab

Lab keamanan cloud yang sepenuhnya otomatis: infrastruktur AWS dibuat lewat Terraform, target sengaja dibuat rentan (DVWA), dipasang IDS (Suricata), diserang dengan skenario nyata (port scanning, brute force SSH, SQL injection) dari mesin attacker, lalu setiap serangan terdeteksi dan dianalisis otomatis lewat script Python yang menghasilkan laporan.

## Problem

Banyak demo security lab dilakukan manual dan tidak reproducible. Project ini membuktikan bahwa seluruh siklus *provision → attack → detect → report* bisa dijalankan ulang dalam hitungan menit, sangat penting saat bekerja dengan sumber daya cloud yang dibatasi waktu (AWS Academy Learner Lab, sesi 4 jam).

## Solution

- **Infrastructure as Code** (Terraform) — provisioning VPC, security group, dan EC2 target sepenuhnya otomatis lewat `terraform apply`, lengkap dengan bootstrap script yang langsung menginstall DVWA + Suricata + CloudWatch Agent saat instance boot.
- **Realistic attack simulation** — nmap (recon), hydra (brute force SSH), sqlmap (SQL injection) dijalankan dari Ubuntu yang berjalan di Windows Subsystem for Linux (WSL), sehingga environment mudah direproduksi oleh pengguna Windows maupun Linux.
- **Automated detection** — Suricata IDS mendeteksi pola serangan secara real-time, log dikirim ke CloudWatch Logs.
- **Automated analysis & reporting** — script Python (boto3) menarik log, mengklasifikasikan jenis serangan, dan menyusun laporan markdown otomatis.

## Architecture

```
Ubuntu (WSL)  →  Attack Scripts  →  EC2 Target (Suricata IDS + DVWA)  →  CloudWatch Logs  →  Python Analysis  →  Markdown Report
```

## Tech stack

| Layer | Tools |
|---|---|
| Infrastructure | Terraform, AWS EC2, AWS CloudWatch |
| Detection | Suricata (open-source IDS) |
| Vulnerable target | DVWA (Damn Vulnerable Web App) |
| Attack simulation | nmap, hydra, sqlmap |
| Analysis | Python 3, boto3 |


## Development Environment

Project ini dikembangkan menggunakan **Ubuntu 24.04 LTS di Windows Subsystem for Linux (WSL)**. Pemilihan WSL membuat proses development lebih stabil, mudah direproduksi, dan tetap memberikan pengalaman command-line Linux tanpa memerlukan dual boot maupun virtual machine.

| Item | Detail |
|---|---|
| Operating System | Ubuntu 24.04 LTS (WSL) |
| Infrastructure | Terraform |
| Cloud Platform | AWS Academy Learner Lab |
| Language | Python 3 |
| Version Control | Git & GitHub |

> **Note**
>
> Project ini awalnya dirancang menggunakan Arch Linux sebagai mesin attacker. Selama pengembangan, environment dipindahkan ke **Ubuntu pada Windows Subsystem for Linux (WSL)** untuk meningkatkan stabilitas, kompatibilitas tool (Terraform, AWS CLI, Python), serta mempermudah reproduksi project oleh pengguna lain.


## Repo structure

```
terraform/        # Infrastructure as code
attack-scripts/   # Script simulasi serangan
analysis/         # Pipeline analisis log Python
docs/             # Laporan hasil & dokumentasi
GUIDE.md          # Panduan lengkap langkah demi langkah
```

## Quick start

Lihat [GUIDE.md](./GUIDE.md) untuk panduan lengkap dari awal sampai akhir.

```bash
cd terraform
terraform init
terraform apply

# tunggu ~3 menit untuk bootstrap selesai, lalu:
ssh -i ~/.ssh/ids-lab-key ubuntu@$(terraform output -raw target_public_ip)
```

## Sample result

Lihat [docs/attack-report-sample.md](./docs/attack-report-sample.md) untuk contoh output laporan deteksi serangan.

## Disclaimer

Project ini dibuat khusus untuk environment lab milik sendiri (AWS Academy Learner Lab). Security group sengaja dibuat terbuka sebagai bagian dari skenario edukasi. Jangan menjalankan attack scripts ke target di luar infrastruktur milik sendiri.
