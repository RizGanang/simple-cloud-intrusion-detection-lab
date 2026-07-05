# Panduan Lengkap: Automated Cloud Intrusion Detection Lab
# (Ubuntu / WSL Ubuntu)

Panduan ini menuntun kamu dari nol sampai project selesai, jalan, dan siap dipajang di GitHub serta portofolio. Disusun untuk konteks: AWS Academy Learner Lab (sesi 4 jam), OS Ubuntu atau WSL Ubuntu di Windows.

Total estimasi waktu: **4 sesi lab AWS** (masing-masing maks 4 jam) + waktu persiapan di luar sesi yang tidak terbatas waktu.

---

## Daftar isi

- [Fase 0 — Persiapan (sebelum sesi lab pertama)](#fase-0)
- [Fase 1 — Sesi 1: Infrastruktur dengan Terraform](#fase-1)
- [Fase 2 — Sesi 2: Verifikasi Suricata dan CloudWatch](#fase-2)
- [Fase 3 — Sesi 3: Simulasi serangan](#fase-3)
- [Fase 4 — Sesi 4: Analisis log dan laporan otomatis](#fase-4)
- [Fase 5 — Cleanup, dokumentasi, push final](#fase-5)
- [Troubleshooting umum](#troubleshooting)
- [Checklist sebelum tiap sesi habis](#checklist)

---

<a name="fase-0"></a>
## Fase 0 — Persiapan (lakukan di luar sesi lab, tidak terbatas waktu)

Semua yang BISA disiapkan di luar sesi harus selesai di sini, supaya saat sesi lab dimulai kamu langsung eksekusi tanpa buang waktu untuk hal administratif.

### 0.1 Install tools di Ubuntu / WSL Ubuntu

```bash
# Update sistem dulu
sudo apt update && sudo apt upgrade -y
```

**Install Terraform (dari repo resmi HashiCorp, supaya dapat versi terbaru):**
```bash
wget -O- https://apt.releases.hashicorp.com/gpg \
  | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg

echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] \
  https://apt.releases.hashicorp.com $(lsb_release -cs) main" \
  | sudo tee /etc/apt/sources.list.d/hashicorp.list

sudo apt update && sudo apt install -y terraform
```

**Install AWS CLI v2 (versi dari apt biasanya sudah lama, pakai installer resmi):**
```bash
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
unzip awscliv2.zip
sudo ./aws/install
rm -rf awscliv2.zip aws/
```

**Install tools lainnya:**
```bash
sudo apt install -y \
    git \
    python3 \
    python3-pip \
    python3-venv \
    openssh-client \
    unzip \
    jq \
    nmap \
    hydra \
    sqlmap \
    curl \
    wget
```

**Verifikasi semua terinstall:**
```bash
terraform -version
aws --version
git --version
nmap --version
hydra -h 2>&1 | head -1
sqlmap --version
python3 --version
```

Semua command di atas harus menampilkan versi, bukan error "command not found".

> **Catatan WSL:** `nmap` di WSL tidak bisa jalankan OS detection (`-O`) karena butuh akses raw socket. Scan biasa (port, service, script) tetap jalan normal dan sudah cukup untuk lab ini.

### 0.2 Generate SSH key pair untuk akses ke EC2

Perintah ini dijalankan di **Ubuntu/WSL kamu** — bukan di AWS. Ini hanya membuat dua file di laptop kamu.

```bash
ssh-keygen -t ed25519 -f ~/.ssh/ids-lab-key -C "ids-lab" -N ""
chmod 600 ~/.ssh/ids-lab-key
```

Hasilnya dua file:
- `~/.ssh/ids-lab-key` → **private key**, simpan di laptop, jangan pernah dibagikan atau di-commit ke GitHub
- `~/.ssh/ids-lab-key.pub` → **public key**, yang nanti Terraform daftarkan ke AWS secara otomatis

Verifikasi file terbuat:
```bash
ls -la ~/.ssh/ids-lab-key*
```

### 0.3 Setup repository GitHub

**Extract project:**
```bash
cd ~/Downloads   # atau folder tempat kamu simpan file zip
unzip cloud-intrusion-detection-lab-v2.zip
cd cloud-intrusion-detection-lab
```

Verifikasi isi folder:
```bash
ls -la
# Harus muncul: analysis/ attack-scripts/ docs/ terraform/ GUIDE.md README.md .gitignore
```

**Inisialisasi Git:**
```bash
git init
git branch -M main
```

**Konfigurasi identitas Git (wajib, hanya perlu sekali):**
```bash
git config --global user.name "Nama Kamu"
git config --global user.email "email_github_kamu@contoh.com"
```

> Gunakan email yang sama dengan akun GitHub kamu supaya commit ter-link ke profil GitHub.

**Buat repo di GitHub:**
1. Buka github.com → klik **New repository**
2. Nama repo: `simple-cloud-intrusion-detection-lab`
3. Visibility: Public
4. **Jangan** centang "Add README" (sudah ada dari zip)
5. Klik **Create repository**

**Hubungkan dan push awal:**
```bash
git remote add origin https://github.com/<username>/simple-cloud-intrusion-detection-lab.git
git add README.md GUIDE.md .gitignore
git commit -m "Initial commit: project structure"
git push -u origin main
```

Saat diminta password → masukkan **Personal Access Token** (bukan password GitHub biasa).

**Cara buat Personal Access Token:**
1. GitHub → klik foto profil → **Settings**
2. Kiri bawah → **Developer settings** → **Personal access tokens** → **Tokens (classic)**
3. **Generate new token (classic)**
4. Beri nama (misal: `wsl-laptop`), centang scope **`repo`**, klik Generate
5. **Copy token sekarang** — hanya ditampilkan sekali

**Supaya tidak perlu input token setiap push:**
```bash
git config --global credential.helper store
```

### 0.4 Pahami batasan AWS Academy Learner Lab

Sebelum masuk sesi pertama, pahami 4 hal ini:

1. **Tidak ada IAM custom.** Hanya bisa pakai role bawaan `LabRole` dan `LabInstanceProfile`. Jangan coba buat IAM role/policy baru di Terraform.
2. **Kredensial expired setiap sesi berakhir.** Setiap mulai sesi baru, AWS Academy beri `access key`, `secret key`, dan `session token` baru lewat tombol **"AWS Details"**.
3. **Region biasanya terkunci ke `us-east-1`.** Cek di pojok kanan atas AWS Console begitu sesi dimulai.
4. **Selalu destroy setelah selesai.** Jalankan `terraform destroy` di akhir sesi supaya credit tidak terkuras saat idle.

---

<a name="fase-1"></a>
## Fase 1 — Sesi 1: Infrastruktur dengan Terraform (target ±3 jam)

**Tujuan sesi ini:** EC2 target hidup, DVWA bisa diakses dari browser, Suricata jalan, SSH ke instance berhasil.

### Langkah 1.1 — Start sesi lab dan ambil kredensial

1. Buka AWS Academy Learner Lab → klik **Start Lab** → tunggu lampu hijau
2. Klik **AWS Details** → **Show** di sebelah AWS CLI
3. Copy seluruh blok `[default]` (berisi 3 baris: access key, secret key, session token)
4. Di Ubuntu/WSL:

```bash
mkdir -p ~/.aws
nano ~/.aws/credentials
```

Paste dengan format persis seperti ini:
```ini
[default]
aws_access_key_id = ASIAxxxxxxxxxxxx
aws_secret_access_key = xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
aws_session_token = xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx...
```

Simpan file (Ctrl+O → Enter → Ctrl+X di nano).

**Verifikasi koneksi:**
```bash
aws sts get-caller-identity
```

Harus muncul JSON berisi `UserId`, `Account`, `Arn` — bukan error. Kalau error, cek ulang apakah credentials sudah di-paste dengan benar dan tidak ada spasi/newline yang tidak sengaja ikut.

### Langkah 1.2 — Cek nama instance profile

```bash
aws iam list-instance-profiles --query "InstanceProfiles[].InstanceProfileName"
```

Catat nama yang muncul. Kalau bukan `LabInstanceProfile`, sesuaikan nilai `lab_instance_profile` di `terraform/variables.tf`.

### Langkah 1.3 — Masuk ke folder Terraform dan jalankan

```bash
cd ~/Downloads/cloud-intrusion-detection-lab/terraform
```

**Init — download provider AWS:**
```bash
terraform init
```

Harus muncul pesan "Terraform has been successfully initialized".

**Plan — preview apa yang akan dibuat:**
```bash
terraform plan
```

Baca output di bagian paling bawah, harus muncul:
```
Plan: 3 to add, 0 to change, 0 to destroy.
```

3 resource yang akan dibuat: 1 EC2 instance, 1 security group, 1 key pair. Kalau angkanya tidak sesuai, jangan lanjut — kirim output plan-nya untuk dicek.

**Apply — buat infrastruktur:**
```bash
terraform apply
```

Ketik `yes` saat diminta konfirmasi. Proses EC2 provisioning biasanya 1-2 menit, lalu bootstrap script jalan otomatis di dalam instance selama ±3-5 menit berikutnya.

### Langkah 1.4 — Catat output dan verifikasi

```bash
terraform output
```

Kamu akan dapat:
- `target_public_ip` — IP EC2 target
- `ssh_command` — command SSH siap pakai
- `dvwa_url` — URL untuk akses DVWA

**Tunggu 5 menit** sejak instance running (waktu bootstrap script selesai), lalu coba SSH:

```bash
ssh -i ~/.ssh/ids-lab-key ubuntu@<target_public_ip>
```

Kalau pertama kali muncul pertanyaan "Are you sure you want to continue connecting?" → ketik `yes`.

**Setelah masuk EC2, cek status bootstrap:**
```bash
# Cek apakah bootstrap selesai tanpa error
cat /var/log/bootstrap.log | tail -20

# Cek status semua service
sudo systemctl status suricata --no-pager
sudo systemctl status apache2 --no-pager
sudo systemctl status mysql --no-pager
sudo systemctl status amazon-cloudwatch-agent --no-pager
```

Semua service harus `active (running)`.

**Cek DVWA di browser:**
Buka `http://<target_public_ip>/DVWA/setup.php`

Kalau muncul halaman DVWA:
1. Klik **Create / Reset Database**
2. Login dengan `admin` / `password`
3. Ini berarti sesi 1 berhasil penuh

**Checkpoint sesi 1 selesai jika:**
- SSH ke EC2 berhasil
- Suricata, Apache, MySQL, CloudWatch Agent semua `active (running)`
- DVWA bisa diakses dan database berhasil dibuat

### Sebelum sesi habis

Dari laptop (bukan EC2):
```bash
cd ~/Downloads/cloud-intrusion-detection-lab
git add terraform/
git commit -m "Sesi 1: infrastruktur Terraform berhasil - EC2, Suricata, DVWA running"
git push
```

---

<a name="fase-2"></a>
## Fase 2 — Sesi 2: Verifikasi Suricata dan CloudWatch (target ±2 jam)

**Tujuan sesi ini:** log dari Suricata dan auth.log benar-benar mengalir ke CloudWatch Logs dan bisa dibaca dari laptop.

### Langkah 2.1 — Start sesi baru dan update kredensial

Setiap sesi baru, wajib update kredensial:
```bash
nano ~/.aws/credentials
# Replace seluruh isi dengan kredensial baru dari AWS Details
```

```bash
aws sts get-caller-identity   # verifikasi
```

### Langkah 2.2 — Cek apakah instance masih ada

```bash
aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=ids-lab-target" \
  --query "Reservations[].Instances[].[InstanceId,State.Name,PublicIpAddress]" \
  --output table
```

- Status `running` → langsung SSH
- Status `stopped` → start dulu:

```bash
# Ganti dengan instance ID kamu
aws ec2 start-instances --instance-ids <instance-id>
# Tunggu ~1 menit lalu SSH
```

- Instance tidak ada sama sekali → jalankan ulang `terraform apply` di folder `terraform/`

### Langkah 2.3 — Verifikasi log group terbentuk di CloudWatch

```bash
aws logs describe-log-groups \
  --query "logGroups[].logGroupName" \
  --output table
```

Harus muncul:
- `ids-lab-suricata-logs`
- `ids-lab-auth-logs`
- `ids-lab-apache-logs`

Kalau belum muncul, SSH ke EC2 dan restart CloudWatch Agent:
```bash
ssh -i ~/.ssh/ids-lab-key ubuntu@<ip>
sudo systemctl restart amazon-cloudwatch-agent
sudo systemctl status amazon-cloudwatch-agent --no-pager
```

### Langkah 2.4 — Test manual: trigger satu event dan cek CloudWatch

Dari laptop, generate satu event login gagal ke EC2:
```bash
ssh wronguser@<target_ip>   # akan langsung ditolak, tapi ter-log
```

Tunggu sekitar 1 menit, lalu cek dari laptop:
```bash
aws logs tail ids-lab-auth-logs --since 5m
```

Kalau muncul baris log berisi `wronguser` atau `Invalid user`, berarti pipeline CloudWatch sudah berfungsi penuh.

### Langkah 2.5 — Test Suricata mendeteksi traffic

Dari laptop, lakukan ping sederhana lalu lihat apakah Suricata mencatat traffic:
```bash
curl -s http://<target_ip>/DVWA/ > /dev/null
```

SSH ke EC2 dan cek:
```bash
ssh -i ~/.ssh/ids-lab-key ubuntu@<ip>
sudo tail -20 /var/log/suricata/eve.json | jq 'select(.event_type=="alert" or .event_type=="http")'
```

Kalau ada output JSON → Suricata aktif memantau traffic.

### Sebelum sesi habis

```bash
git add docs/
git commit -m "Sesi 2: CloudWatch logging terverifikasi, Suricata memantau traffic"
git push
```

---

<a name="fase-3"></a>
## Fase 3 — Sesi 3: Simulasi serangan (target ±2 jam)

**Tujuan sesi ini:** menjalankan 3 jenis serangan dan memverifikasi semuanya terdeteksi di log Suricata.

> Buka **2 terminal** sebelum mulai:
> - Terminal A: di laptop untuk jalankan serangan
> - Terminal B: SSH ke EC2 untuk monitor Suricata live

**Terminal B — monitor Suricata live:**
```bash
ssh -i ~/.ssh/ids-lab-key ubuntu@<target_ip>
sudo tail -f /var/log/suricata/eve.json | jq 'select(.event_type=="alert") | {time: .timestamp, alert: .alert.signature, src: .src_ip}'
```

Biarkan terminal ini tetap terbuka selama semua serangan dijalankan — ini tampilan live yang bagus untuk screenshot portofolio.

### Langkah 3.1 — Reconnaissance (port scanning)

Di **Terminal A** (laptop):
```bash
cd ~/Downloads/cloud-intrusion-detection-lab/attack-scripts
chmod +x *.sh
./recon.sh <target_ip>
```

Script ini menjalankan 4 tahap scan secara berurutan. Perhatikan Terminal B — seharusnya muncul alert dengan signature `LAB - Possible Port Scan Detected`.

### Langkah 3.2 — Brute Force SSH

Di **Terminal A**:
```bash
./bruteforce.sh <target_ip>
```

Hydra akan mencoba 14 password dari wordlist kecil. Di Terminal B seharusnya muncul alert `LAB - SSH Brute Force Attempt` dan/atau `LAB - Possible Port Scan Detected`.

Verifikasi tambahan langsung di EC2 (Terminal B):
```bash
sudo grep "Failed password" /var/log/auth.log | tail -10
```

### Langkah 3.3 — SQL Injection ke DVWA

**Persiapan dulu:**
1. Buka `http://<target_ip>/DVWA` di browser
2. Login: `admin` / `password`
3. Klik menu **DVWA Security** → set ke **low** → klik **Submit**
4. Klik menu **SQL Injection** di sidebar kiri
5. Buka DevTools browser: tekan **F12** → tab **Application** (Chrome) atau **Storage** (Firefox) → **Cookies** → copy nilai `PHPSESSID`

Di **Terminal A**:
```bash
./sqli_test.sh <target_ip> <nilai_PHPSESSID>
```

Script ini berjalan 3 tahap (detect → enumerate database → dump tabel). Di Terminal B seharusnya muncul alert `LAB - sqlmap Scanner Detected` dan `LAB - SQL Injection UNION SELECT`.

### Langkah 3.4 — Verifikasi lengkap dari EC2

Di **Terminal B**, jalankan script verifikasi:
```bash
# Upload dulu script-nya ke EC2
# (dari Terminal A, laptop)
scp -i ~/.ssh/ids-lab-key \
  ~/Downloads/cloud-intrusion-detection-lab/attack-scripts/verify_detection.sh \
  ubuntu@<target_ip>:~/

# Lalu di Terminal B (EC2):
bash ~/verify_detection.sh
```

Output akan menampilkan ringkasan semua alert per kategori. **Ambil screenshot output ini** — ini bukti utama untuk portofolio.

### Sebelum sesi habis

```bash
# Dari laptop
mkdir -p ~/Downloads/cloud-intrusion-detection-lab/docs/screenshots
# Pindahkan screenshot ke folder ini

git add attack-scripts/ docs/screenshots/
git commit -m "Sesi 3: simulasi 3 jenis serangan berhasil dijalankan dan terdeteksi Suricata"
git push
```

---

<a name="fase-4"></a>
## Fase 4 — Sesi 4: Analisis log dan laporan otomatis (target ±3 jam)

**Tujuan sesi ini:** script Python menarik log dari CloudWatch, mengklasifikasikan serangan, dan menghasilkan laporan markdown otomatis.

### Langkah 4.1 — Update kredensial sesi baru

```bash
nano ~/.aws/credentials
# Paste kredensial baru
aws sts get-caller-identity   # verifikasi
```

### Langkah 4.2 — Setup environment Python

```bash
cd ~/Downloads/cloud-intrusion-detection-lab/analysis
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
```

### Langkah 4.3 — Jalankan pipeline analisis

```bash
python main.py
```

Script ini secara berurutan:
1. Memanggil `fetch_logs.py` → ambil log dari 3 log group CloudWatch (180 menit terakhir)
2. Memanggil `parser.py` → klasifikasikan tiap event jadi kategori serangan
3. Memanggil `report_generator.py` → tulis hasil ke `docs/attack-report.md`

Cek hasilnya:
```bash
cat ../docs/attack-report.md
```

### Langkah 4.4 — Kalau hasil kosong atau kurang akurat

**Log kosong total:**
```bash
# Cek apakah log group ada isinya
aws logs describe-log-streams \
  --log-group-name ids-lab-suricata-logs \
  --query "logStreams[].logStreamName"
```

Kalau ada stream → coba perluas jendela waktu di `fetch_logs.py`, ubah `minutes=180` jadi `minutes=360` (atau lebih).

**Semua masuk "Lainnya / Belum Terklasifikasi":**

Print raw event dulu untuk lihat format aslinya:
```bash
python3 - << 'PYEOF'
import boto3
client = boto3.client("logs", region_name="us-east-1")
resp = client.filter_log_events(logGroupName="ids-lab-suricata-logs", limit=3)
for e in resp.get("events", []):
    print(e["message"][:300])
    print("---")
PYEOF
```

Sesuaikan pola keyword di `parser.py` dengan format yang muncul.

### Langkah 4.5 — Tambahkan hasil laporan ke README

Buka `README.md`, tambahkan cuplikan tabel dari `docs/attack-report.md` ke bagian **Sample result** — supaya orang yang buka repo kamu di GitHub langsung lihat hasil nyata tanpa perlu jalankan apa pun.

### Sebelum sesi habis

```bash
deactivate
cd ~/Downloads/cloud-intrusion-detection-lab
git add analysis/ docs/attack-report.md README.md
git commit -m "Sesi 4: pipeline Python selesai, laporan deteksi serangan otomatis berhasil dibuat"
git push
```

---

<a name="fase-5"></a>
## Fase 5 — Cleanup, dokumentasi, dan push final

### Langkah 5.1 — Destroy infrastruktur AWS (WAJIB)

```bash
cd ~/Downloads/cloud-intrusion-detection-lab/terraform
terraform destroy
```

Ketik `yes`. Ini menghapus EC2, security group, dan key pair dari AWS supaya credit Learner Lab tidak terus terpakai.

Verifikasi semua terhapus:
```bash
aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=ids-lab-target" \
  --query "Reservations[].Instances[].State.Name"
# Harus kosong atau "terminated"
```

### Langkah 5.2 — Final polish README

Pastikan `README.md` punya semua ini:
- Deskripsi singkat (problem → solution → result) di paling atas
- Diagram arsitektur (simpan sebagai `docs/architecture.png`)
- Tabel tech stack
- Link ke `GUIDE.md`
- Contoh output laporan deteksi
- Disclaimer penggunaan

### Langkah 5.3 — Tambahkan topics di GitHub

Buka halaman repo GitHub → klik ikon gear di "About" → tambahkan topics:

```
aws terraform cybersecurity intrusion-detection suricata dvwa python iac
```

### Langkah 5.4 — Push final dan pin repo

```bash
git add .
git commit -m "Final: dokumentasi lengkap, project selesai"
git push
```

Buka profil GitHub → **Customize your pins** → pilih repo ini supaya muncul pertama di profil kamu.

---

<a name="troubleshooting"></a>
## Troubleshooting umum

| Masalah | Kemungkinan sebab | Solusi |
|---|---|---|
| `terraform apply` error "UnauthorizedOperation" | Kredensial session token expired | Update `~/.aws/credentials` dengan kredensial baru dari AWS Academy |
| `terraform apply` error "InvalidParameterValue" soal instance profile | Nama LabInstanceProfile salah | Jalankan `aws iam list-instance-profiles` dan sesuaikan `variables.tf` |
| `terraform apply` error "no such file" soal public key | SSH key belum dibuat | Jalankan `ssh-keygen -t ed25519 -f ~/.ssh/ids-lab-key -N ""` dulu |
| SSH "Connection refused" | Bootstrap belum selesai | Tunggu 5 menit sejak instance running, coba lagi |
| SSH "Permission denied (publickey)" | Key pair tidak cocok | Pastikan `terraform apply` dijalankan setelah `ssh-keygen`, cek `~/.ssh/ids-lab-key.pub` ada |
| DVWA blank page / error 500 | Bootstrap gagal di step PHP/MySQL | SSH masuk, `sudo cat /var/log/bootstrap.log` untuk cek error |
| CloudWatch log group tidak muncul | CloudWatch Agent gagal start | SSH masuk, `sudo systemctl restart amazon-cloudwatch-agent` |
| `nmap -O` error di WSL | WSL tidak punya akses raw socket | Lewati opsi `-O`, gunakan scan biasa — sudah cukup untuk trigger Suricata |
| `hydra` tidak menemukan password yang cocok | Normal — tujuannya trigger DETEKSI bukan crack password | Lihat Suricata alert, bukan hasil hydra |
| `sqlmap` tidak menemukan injection point | PHPSESSID expired atau security level bukan "low" | Buka ulang DVWA, set ulang security ke "low", copy PHPSESSID baru |
| `python main.py` hasilnya kosong | Jendela waktu terlalu sempit | Ubah `minutes=180` di `fetch_logs.py` menjadi `minutes=600` |

---

<a name="checklist"></a>
## Checklist sebelum tiap sesi lab habis

- [ ] Semua perubahan sudah `git commit` dan `git push`
- [ ] Catat IP publik EC2 (kalau lanjut sesi berikutnya tanpa rebuild)
- [ ] File `terraform.tfstate` masih ada di folder `terraform/` (jangan dihapus)
- [ ] Screenshot hasil penting sudah disimpan ke `docs/screenshots/`
- [ ] Kalau ini sesi terakhir: jalankan `terraform destroy`
