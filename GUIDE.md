# Panduan Lengkap: Automated Cloud Intrusion Detection Lab

Panduan ini menuntun kamu dari nol — belum ada apa-apa — sampai project ini selesai, jalan, dan siap dipajang di GitHub serta portofolio. Disusun khusus untuk konteks kamu: AWS Academy Learner Lab (sesi 4 jam), laptop AMD A4-9125 / RAM 8GB, OS Arch Linux.

Total estimasi waktu: **4 sesi lab AWS** (masing-masing maks 4 jam) + waktu persiapan di luar sesi yang tidak terbatas waktu.

---

## Daftar isi

- [Fase 0 — Persiapan (sebelum sesi lab pertama)](#fase-0)
- [Fase 1 — Sesi 1: Infrastruktur dengan Terraform](#fase-1)
- [Fase 2 — Sesi 2: Hardening konfigurasi Suricata & CloudWatch](#fase-2)
- [Fase 3 — Sesi 3: Simulasi serangan](#fase-3)
- [Fase 4 — Sesi 4: Analisis log & laporan otomatis](#fase-4)
- [Fase 5 — Cleanup, dokumentasi, push ke GitHub](#fase-5)
- [Troubleshooting umum](#troubleshooting)
- [Checklist sebelum tiap sesi habis](#checklist)

---

<a name="fase-0"></a>
## Fase 0 — Persiapan (lakukan di luar sesi lab, tidak terbatas waktu)

Ini fase paling penting. Karena sesi lab cuma 4 jam, semua hal yang BISA disiapkan di luar sesi harus selesai di sini supaya saat sesi lab dimulai, kamu langsung eksekusi tanpa buang waktu untuk hal administratif.

### 0.1 Install tools yang dibutuhkan di Arch Linux

```bash
# Update sistem dulu
sudo pacman -Syu

# Tools inti
sudo pacman -S terraform aws-cli git python python-pip openssh

# Tools security/attack
sudo pacman -S nmap hydra sqlmap

# (Opsional) jq untuk membaca JSON log Suricata lebih nyaman di terminal
sudo pacman -S jq
```

Verifikasi semua terinstall:
```bash
terraform -version
aws --version
nmap --version
hydra -h | head -1
sqlmap --version
python3 --version
```

### 0.2 Generate SSH key pair untuk akses ke EC2

```bash
ssh-keygen -t ed25519 -f ~/.ssh/ids-lab-key -C "ids-lab" -N ""
```

Ini membuat dua file: `~/.ssh/ids-lab-key` (private, JANGAN dibagikan/commit) dan `~/.ssh/ids-lab-key.pub` (public, akan dipakai Terraform). Pastikan permission private key benar:

```bash
chmod 600 ~/.ssh/ids-lab-key
```

### 0.3 Setup repository GitHub

```bash
mkdir cloud-intrusion-detection-lab
cd cloud-intrusion-detection-lab
git init
git branch -M main
```

Salin semua file dari struktur project ini (`terraform/`, `attack-scripts/`, `analysis/`, `docs/`, `README.md`, `GUIDE.md`, `.gitignore`) ke folder ini. Lalu buat repo kosong di GitHub (lewat web), dan hubungkan:

```bash
git remote add origin https://github.com/<username>/cloud-intrusion-detection-lab.git
git add README.md GUIDE.md .gitignore
git commit -m "Initial commit: project structure"
git push -u origin main
```

Catatan: untuk sekarang baru push file dokumentasi dasar. File Terraform/script akan ditambahkan progresif tiap sesi — ini bagus untuk portofolio karena histori commit menunjukkan progres kerja yang nyata, bukan satu commit besar di akhir.

### 0.4 Pahami batasan AWS Academy Learner Lab

Sebelum masuk sesi pertama, pastikan kamu paham 4 hal ini:

1. **Tidak ada IAM custom.** Kamu hanya bisa pakai role bawaan (`LabRole` untuk service, `LabInstanceProfile` untuk EC2). Jangan coba buat IAM role/policy baru di Terraform — akan ditolak.
2. **Kredensial expired setiap sesi berakhir.** Setiap mulai sesi baru, AWS Academy memberi `access key`, `secret key`, dan `session token` baru lewat tombol "AWS Details" di halaman lab.
3. **Region biasanya terkunci ke `us-east-1`.** Cek di pojok kanan atas AWS Console begitu sesi dimulai.
4. **Budget terbatas** (biasanya beberapa puluh dolar credit). Pakai instance kecil (`t2.micro`/`t3.micro`) dan selalu destroy setelah selesai supaya credit tidak terkuras saat idle.

---

<a name="fase-1"></a>
## Fase 1 — Sesi 1: Infrastruktur dengan Terraform (target ±3 jam)

**Tujuan sesi ini:** EC2 target hidup, DVWA bisa diakses dari browser, Suricata jalan, dan SSH ke instance berhasil.

### Langkah 1.1 — Start sesi lab dan ambil kredensial

1. Buka AWS Academy Learner Lab, klik **Start Lab**, tunggu lampu hijau.
2. Klik **AWS Details** → **Show** di sebelah AWS CLI.
3. Copy isi `[default]` block (access key, secret key, session token).
4. Di Arch Linux, edit `~/.aws/credentials`:

```bash
mkdir -p ~/.aws
nano ~/.aws/credentials
```

Isi dengan format:
```ini
[default]
aws_access_key_id = ASIAxxxxxxxxxxxx
aws_secret_access_key = xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
aws_session_token = xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx...
```

Verifikasi koneksi:
```bash
aws sts get-caller-identity
```
Kalau muncul informasi akun (bukan error), kamu sudah terkoneksi.

### Langkah 1.2 — Cek nama instance profile yang tersedia

Karena nama `LabInstanceProfile` bisa sedikit berbeda tergantung konfigurasi course:

```bash
aws iam list-instance-profiles --query "InstanceProfiles[].InstanceProfileName"
```

Catat nama yang muncul, sesuaikan dengan variabel `lab_instance_profile` di `terraform/variables.tf` kalau berbeda.

### Langkah 1.3 — Review file Terraform

Buka `terraform/main.tf`, `variables.tf`, `outputs.tf`. Pastikan kamu paham tiap bagian (jangan blind-copy):

- `data "aws_ami" "ubuntu"` — mencari AMI Ubuntu 22.04 terbaru otomatis, supaya tidak hardcode ID yang bisa basi.
- `aws_security_group.target_sg` — **sengaja dibuat terbuka** (port 22 dan 80 ke `0.0.0.0/0`). Ini bagian dari skenario lab, bukan kesalahan konfigurasi.
- `aws_instance.target` — pakai `user_data` yang menjalankan `scripts/bootstrap.sh` otomatis saat boot.

### Langkah 1.4 — Jalankan Terraform

```bash
cd terraform
terraform init
```

`init` akan download provider AWS. Setelah selesai:

```bash
terraform plan
```

Baca outputnya — pastikan yang akan dibuat cuma: 1 security group, 1 key pair, 1 EC2 instance. Kalau sudah sesuai:

```bash
terraform apply
```

Ketik `yes` saat diminta konfirmasi. Proses ini biasanya 1-2 menit untuk EC2 provisioning (bootstrap script di dalamnya jalan belakangan, butuh 2-3 menit tambahan).

### Langkah 1.5 — Verifikasi instance hidup

Catat output dari Terraform:
```bash
terraform output
```

Kamu akan dapat `target_public_ip`, `ssh_command`, dan `dvwa_url`. Tunggu sekitar 3 menit (waktu bootstrap script jalan), lalu coba SSH:

```bash
ssh -i ~/.ssh/ids-lab-key ubuntu@<target_public_ip>
```

Setelah masuk, cek apakah bootstrap berhasil:
```bash
cat /var/log/bootstrap.log | tail -30
sudo systemctl status suricata
sudo systemctl status apache2
```

Lalu buka `http://<target_public_ip>/DVWA/setup.php` di browser. Kalau muncul halaman setup DVWA, klik **Create / Reset Database**. Login dengan `admin` / `password` (default DVWA).

**Checkpoint sesi 1 selesai jika:** SSH berhasil, Suricata `active (running)`, DVWA bisa diakses dan database berhasil dibuat.

### Sebelum sesi habis

```bash
cd ..
git add terraform/
git commit -m "Sesi 1: infrastruktur Terraform - EC2, Suricata, DVWA berhasil deploy"
git push
```

**Jangan jalankan `terraform destroy` dulu** kalau masih ingin lanjut di sesi 2 dengan instance yang sama — biasanya Learner Lab cuma menghentikan (stop) instance, bukan menghapusnya, saat sesi berakhir. Tapi jangan 100% bergantung pada ini; kalau ragu, simpan dulu `terraform.tfstate` (jangan dihapus, walau tidak di-commit ke git).

---

<a name="fase-2"></a>
## Fase 2 — Sesi 2: Hardening konfigurasi Suricata & CloudWatch (target ±3 jam)

**Tujuan sesi ini:** log dari Suricata dan auth.log benar-benar mengalir ke CloudWatch Logs, dan kamu bisa melihatnya dari AWS Console maupun CLI.

### Langkah 2.1 — Restart sesi & cek instance

Ulangi langkah 1.1 (update kredensial baru di `~/.aws/credentials`).

Cek apakah instance masih ada:
```bash
aws ec2 describe-instances --filters "Name=tag:Name,Values=ids-lab-target" \
  --query "Reservations[].Instances[].State.Name"
```

- Kalau status `stopped` → start manual: `aws ec2 start-instances --instance-ids <instance-id>`
- Kalau instance hilang sama sekali → jalankan ulang `terraform apply` dari folder `terraform/` (akan rebuild dari nol, ini bukti pentingnya IaC).

### Langkah 2.2 — Verifikasi log group sudah terbentuk

```bash
aws logs describe-log-groups --query "logGroups[].logGroupName"
```

Harus muncul `ids-lab-suricata-logs` dan `ids-lab-auth-logs`. Kalau belum muncul, SSH ke instance dan cek status agent:

```bash
ssh -i ~/.ssh/ids-lab-key ubuntu@<ip>
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -a status
```

Kalau statusnya tidak running, restart:
```bash
sudo systemctl restart amazon-cloudwatch-agent
```

### Langkah 2.3 — Tes manual: generate satu event dan cek apakah masuk ke CloudWatch

Dari instance, coba trigger sesuatu yang akan tercatat di auth.log:
```bash
ssh nonexistentuser@localhost   # akan gagal, tapi tercatat
```

Tunggu ~1 menit, lalu dari laptop kamu (Arch Linux):
```bash
aws logs tail ids-lab-auth-logs --since 5m
```

Kalau muncul baris log soal `nonexistentuser`, berarti pipeline log sudah benar.

### Langkah 2.4 — Custom Suricata rule (opsional tapi menambah nilai portofolio)

Tambahkan rule custom sederhana untuk mendeteksi akses ke halaman DVWA tertentu (contoh: usaha akses ke endpoint admin):

```bash
sudo nano /etc/suricata/rules/local.rules
```

Isi:
```
alert http any any -> any any (msg:"Possible DVWA SQLi attempt"; content:"UNION SELECT"; nocase; http_uri; sid:1000001; rev:1;)
alert http any any -> any any (msg:"Suspicious admin path access"; content:"/admin"; http_uri; sid:1000002; rev:1;)
```

Tambahkan referensi file ini ke konfigurasi utama:
```bash
sudo nano /etc/suricata/suricata.yaml
# cari bagian "rule-files:" lalu tambahkan: - local.rules
sudo systemctl restart suricata
```

### Sebelum sesi habis

```bash
git add docs/
git commit -m "Sesi 2: CloudWatch logging terverifikasi, custom Suricata rules ditambahkan"
git push
```

---

<a name="fase-3"></a>
## Fase 3 — Sesi 3: Simulasi serangan (target ±2 jam)

**Tujuan sesi ini:** menjalankan 3 jenis serangan (recon, brute force, SQL injection) dan memverifikasi semuanya tercatat di log.

### Langkah 3.1 — Reconnaissance (port scanning)

Dari Arch Linux:
```bash
cd attack-scripts
chmod +x recon.sh
./recon.sh <target_public_ip>
```

Setelah selesai, cek dari SSH ke EC2 apakah Suricata mendeteksinya:
```bash
ssh -i ~/.ssh/ids-lab-key ubuntu@<ip>
sudo tail -f /var/log/suricata/eve.json | jq 'select(.event_type=="alert")'
```

Biarkan terminal ini tetap terbuka (tab terpisah) sebagai live monitor selama serangan berikutnya dijalankan — ini juga bagus untuk screenshot/demo portofolio.

### Langkah 3.2 — Brute force SSH

Di terminal lain (laptop):
```bash
chmod +x bruteforce.sh
./bruteforce.sh <target_public_ip>
```

Perhatikan terminal monitor Suricata — seharusnya muncul alert terkait SSH brute force atau banyak koneksi singkat ke port 22.

### Langkah 3.3 — SQL Injection ke DVWA

1. Login ke DVWA di browser (`admin`/`password`)
2. Klik menu **DVWA Security**, set ke **low**
3. Buka **DevTools** browser (F12) → tab **Application/Storage** → **Cookies** → copy value `PHPSESSID`
4. Jalankan:
```bash
chmod +x sqli_test.sh
./sqli_test.sh <target_public_ip> <PHPSESSID_value>
```

Cek lagi terminal monitor Suricata untuk alert terkait SQL injection.

### Langkah 3.4 — Screenshot untuk portofolio

Ambil screenshot dari:
- Terminal `recon.sh` yang menunjukkan hasil scan
- Terminal Suricata monitor yang menunjukkan alert ter-trigger real-time
- Hasil `sqlmap` yang menunjukkan database berhasil diekstrak nama-nya (bukti SQLi sukses)

Simpan semua ke folder `docs/screenshots/` di repo kamu — ini elemen visual yang sangat membantu README di GitHub nanti.

### Sebelum sesi habis

```bash
mkdir -p docs/screenshots
# copy screenshot kamu ke sini
git add attack-scripts/ docs/screenshots/
git commit -m "Sesi 3: simulasi serangan berhasil dijalankan dan terdeteksi Suricata"
git push
```

---

<a name="fase-4"></a>
## Fase 4 — Sesi 4: Analisis log & laporan otomatis (target ±3 jam)

**Tujuan sesi ini:** script Python berhasil menarik log dari CloudWatch, mengklasifikasikan jenis serangan, dan menghasilkan laporan markdown otomatis.

### Langkah 4.1 — Setup environment Python

```bash
cd analysis
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
```

### Langkah 4.2 — Update kredensial sesi baru

Sama seperti sesi sebelumnya — update `~/.aws/credentials` dengan kredensial baru dari AWS Academy.

### Langkah 4.3 — Jalankan pipeline analisis

```bash
python main.py
```

Script ini akan:
1. Mengambil log dari `ids-lab-suricata-logs` dan `ids-lab-auth-logs` (180 menit terakhir — sesuaikan kalau serangan dilakukan lebih lama dari itu)
2. Mengklasifikasikan tiap log jadi kategori serangan (Port Scanning, Brute Force, SQL Injection, dll)
3. Menulis hasilnya ke `docs/attack-report.md`

Cek hasilnya:
```bash
cat ../docs/attack-report.md
```

### Langkah 4.4 — Kalau hasil masih kosong / kurang akurat

Ini wajar terjadi di percobaan pertama. Cek satu per satu:

- **Log kosong total** → cek lagi apakah CloudWatch Agent masih jalan di EC2, dan apakah jendela waktu (`minutes=180`) mencakup waktu serangan dijalankan di sesi 3.
- **Semua masuk kategori "Lainnya / Belum Terklasifikasi"** → buka isi mentah satu log event (print raw message-nya), sesuaikan pola regex/keyword di `parser.py` dengan format aktual yang muncul di log kamu. Format eve.json Suricata bisa sedikit berbeda tergantung versi.

### Langkah 4.5 — Render laporan ke README

Salin ringkasan hasil dari `docs/attack-report.md` ke bagian "Sample result" di `README.md` utama, supaya orang yang membuka repo kamu di GitHub langsung melihat hasil nyata tanpa perlu menjalankan apa pun.

### Sebelum sesi habis

```bash
deactivate
cd ..
git add analysis/ docs/attack-report.md README.md
git commit -m "Sesi 4: pipeline analisis Python selesai, laporan deteksi serangan berhasil dibuat"
git push
```

---

<a name="fase-5"></a>
## Fase 5 — Cleanup, dokumentasi, dan push final ke GitHub

Ini dilakukan di akhir sesi 4 atau sesi tambahan singkat, tidak perlu menunggu instance EC2 lagi.

### Langkah 5.1 — Destroy infrastruktur (PENTING, jangan lupa)

```bash
cd terraform
terraform destroy
```

Ketik `yes`. Ini menghapus EC2, security group, dan key pair dari AWS — supaya credit Learner Lab kamu tidak terus terpakai dan supaya lab dalam kondisi bersih untuk siapa pun (termasuk kamu sendiri) yang ingin reproduce dari nol.

### Langkah 5.2 — Final polish README

Pastikan `README.md` di root repo punya:
- Penjelasan singkat problem → solution → result (3-4 kalimat di paling atas)
- Diagram arsitektur (boleh screenshot dari diagram yang sudah dibuat, simpan sebagai `docs/architecture.png`)
- Tabel tech stack
- Link ke `GUIDE.md` ini untuk yang ingin reproduce
- Contoh hasil laporan deteksi
- Disclaimer etika (hanya untuk lab milik sendiri)

### Langkah 5.3 — Tambahkan topik/tags di GitHub

Di halaman repo GitHub, klik ikon gear di "About", tambahkan topics: `aws`, `terraform`, `cybersecurity`, `intrusion-detection`, `suricata`, `linux`, `iac`. Ini membantu recruiter/HR menemukan project kamu lewat pencarian GitHub.

### Langkah 5.4 — Pin repo ini di profil GitHub

Buka profil GitHub kamu → Customize your pins → pilih repo ini supaya jadi yang pertama dilihat orang yang mengunjungi profil kamu.

---

<a name="troubleshooting"></a>
## Troubleshooting umum

| Masalah | Kemungkinan sebab | Solusi |
|---|---|---|
| `terraform apply` error "UnauthorizedOperation" | Kredensial session token sudah expired | Update ulang `~/.aws/credentials` dengan kredensial baru dari AWS Academy |
| `terraform apply` error soal IAM role | Nama instance profile salah | Jalankan `aws iam list-instance-profiles` dan sesuaikan `variables.tf` |
| SSH "Connection refused" | Instance belum selesai boot, atau security group salah | Tunggu 1-2 menit lagi, cek `aws ec2 describe-instances` untuk status |
| DVWA blank page / error koneksi DB | Bootstrap script belum selesai, atau gagal di step MySQL | SSH masuk, cek `cat /var/log/bootstrap.log` |
| CloudWatch log group tidak muncul | CloudWatch Agent gagal start | SSH masuk, `sudo systemctl status amazon-cloudwatch-agent`, restart kalau perlu |
| `hydra` tidak menemukan kredensial yang benar | Wordlist tidak mencakup password yang dipakai | Edit `wordlist_small.txt`, tambahkan password yang dipakai user `ubuntu` (default Ubuntu AMI biasanya tidak punya password login, brute force SSH key-based tidak akan berhasil — ini normal, tujuannya melihat DETEKSI bukan keberhasilan brute force) |
| `sqlmap` tidak menemukan injection point | Security level DVWA bukan "low", atau cookie session salah | Pastikan sudah set security level dan PHPSESSID valid & belum expired |

---

<a name="checklist"></a>
## Checklist sebelum tiap sesi lab habis

- [ ] Semua perubahan kode sudah `git commit` dan `git push`
- [ ] Catat IP publik EC2 terakhir (kalau mau lanjut sesi berikutnya tanpa rebuild)
- [ ] Simpan `terraform.tfstate` lokal (jangan dihapus, walau tidak di-push ke GitHub)
- [ ] Kalau ini sesi terakhir project: jalankan `terraform destroy`
- [ ] Screenshot hasil penting sebelum environment hilang/berubah
