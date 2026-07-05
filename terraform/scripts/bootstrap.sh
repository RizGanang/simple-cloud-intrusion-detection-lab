#!/bin/bash
# Bootstrap script - Automated Cloud Intrusion Detection Lab
# Semua fix sudah diincorporate berdasarkan hasil debugging session nyata.
# Log: /var/log/bootstrap.log

exec > /var/log/bootstrap.log 2>&1
set -x

log()   { echo ""; echo "========== $1 =========="; echo ""; }
ok()    { echo "[OK] $1"; }
fail()  { echo "[GAGAL] $1"; }
check() { [ $? -eq 0 ] && ok "$1" || fail "$1"; }

# ============================================================
log "0/7 - Swap Memory 2GB"
# ============================================================
# t2.micro hanya 1GB RAM. MySQL+Apache+Suricata butuh lebih.
# Tanpa swap, OS akan kill salah satu proses secara random.
fallocate -l 2G /swapfile
chmod 600 /swapfile
mkswap /swapfile
swapon /swapfile
echo '/swapfile none swap sw 0 0' >> /etc/fstab
check "Swap 2GB aktif"
free -h

# ============================================================
log "1/7 - Update sistem"
# ============================================================
apt-get update -y
export DEBIAN_FRONTEND=noninteractive
apt-get upgrade -y -o Dpkg::Options::="--force-confold"
check "System update"

# ============================================================
log "2/7 - Install dependencies"
# ============================================================
# php-xml dan php-mbstring: dibutuhkan DVWA v2.3
# jq: untuk parsing eve.json Suricata di terminal
apt-get install -y \
    apache2 \
    mysql-server \
    php php-mysqli php-gd php-xml php-mbstring libapache2-mod-php \
    git unzip curl wget jq \
    suricata
check "Install semua package"

# ============================================================
log "3/7 - Setup DVWA v2.3"
# ============================================================
cd /var/www/html
rm -f index.html

# Clone versi 2.3 yang sudah teruji kompatibel dengan MySQL Ubuntu 22.04
# Jangan pakai main/master karena versi terbaru punya bug SQLITE constant
git clone --branch 2.3 https://github.com/digininja/DVWA.git
check "Clone DVWA v2.3"

# --- Fix 1: Config file ---
# Buat config langsung dengan format yang benar untuk v2.3
# SQLI_DB = 'MySQL' wajib ada, tanpa ini dvwaSQLiDBGet() return null
# dan $DBMS tidak ter-set -> fatal error di semua halaman DVWA
cat > /var/www/html/DVWA/config/config.inc.php << 'DVWACONFIG'
<?php

$_DVWA = array();

$_DVWA[ 'db_server' ]   = '127.0.0.1';
$_DVWA[ 'db_database' ] = 'dvwa';
$_DVWA[ 'db_user' ]     = 'dvwa';
$_DVWA[ 'db_password' ] = 'dvwapassword123';
$_DVWA[ 'db_port' ]     = '3306';
$_DVWA[ 'SQLI_DB' ]     = 'MySQL';

$_DVWA[ 'default_security_level' ] = 'low';

$_DVWA[ 'recaptcha_public_key' ]  = '';
$_DVWA[ 'recaptcha_private_key' ] = '';

?>
DVWACONFIG
check "Config DVWA dibuat"

# --- Fix 2: MySQL.php - ALTER TABLE syntax ---
# DVWA v2.3 pakai "ADD COLUMN IF NOT EXISTS" yang tidak support
# di MySQL 8.0 Ubuntu 22.04 dalam konteks ALTER TABLE.
# Hapus "IF NOT EXISTS" supaya syntax valid.
sed -i 's/ADD COLUMN IF NOT EXISTS role/ADD COLUMN role/g' \
    /var/www/html/DVWA/dvwa/includes/DBMS/MySQL.php
sed -i 's/ADD COLUMN IF NOT EXISTS account_enabled/ADD COLUMN account_enabled/g' \
    /var/www/html/DVWA/dvwa/includes/DBMS/MySQL.php
check "Fix MySQL.php ALTER TABLE syntax"

# --- Fix 3: dvwaPage.inc.php - $DBMS tidak ter-inisialisasi ---
# DVWA v2.3 pakai $DBMS sebagai variable global tapi tidak
# pernah di-set sebelum dipakai. Tambah inisialisasi dari
# dvwaSQLiDBGet() tepat sebelum blok if($DBMS == 'MySQL').
# Tanpa fix ini: "Undefined variable $DBMS" di setiap halaman.
DBMS_LINE=$(grep -n "if( \$DBMS == 'MySQL' )" \
    /var/www/html/DVWA/dvwa/includes/dvwaPage.inc.php | head -1 | cut -d: -f1)
if [ -n "$DBMS_LINE" ]; then
    INSERT_LINE=$((DBMS_LINE - 1))
    sed -i "${INSERT_LINE} i\\\$DBMS = dvwaSQLiDBGet();" \
        /var/www/html/DVWA/dvwa/includes/dvwaPage.inc.php
    ok "Fix \$DBMS inisialisasi di baris $INSERT_LINE"
else
    fail "Baris if DBMS tidak ditemukan - skip fix ini"
fi

# --- Fix 4: SQLITE constant tidak terdefinisi ---
# dvwaPage.inc.php pakai konstanta SQLITE (tanpa kutip) di fungsi
# dvwaDatabaseConnect(). Konstanta ini tidak pernah di-define,
# harusnya string 'SQLITE'. Tanpa fix: fatal error di login.php.
sed -i "s/== SQLITE/== 'SQLITE'/g" \
    /var/www/html/DVWA/dvwa/includes/dvwaPage.inc.php
check "Fix SQLITE constant -> string"

# --- Setup MySQL ---
# Buat user dvwa di KEDUA localhost DAN 127.0.0.1:
# - PHP dengan db_server='127.0.0.1' pakai TCP -> butuh user '127.0.0.1'
# - Beberapa context PHP internal pakai socket -> butuh user 'localhost'
# mysql_native_password: lebih kompatibel dengan PHP mysqli
# daripada default caching_sha2_password di MySQL 8.0
mysql -e "CREATE DATABASE IF NOT EXISTS dvwa \
    CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
mysql -e "DROP USER IF EXISTS 'dvwa'@'localhost';"
mysql -e "DROP USER IF EXISTS 'dvwa'@'127.0.0.1';"
mysql -e "CREATE USER 'dvwa'@'localhost' \
    IDENTIFIED WITH mysql_native_password BY 'dvwapassword123';"
mysql -e "CREATE USER 'dvwa'@'127.0.0.1' \
    IDENTIFIED WITH mysql_native_password BY 'dvwapassword123';"
mysql -e "GRANT ALL PRIVILEGES ON dvwa.* TO 'dvwa'@'localhost';"
mysql -e "GRANT ALL PRIVILEGES ON dvwa.* TO 'dvwa'@'127.0.0.1';"
mysql -e "FLUSH PRIVILEGES;"
check "MySQL user dan database dvwa"

# --- Permissions ---
chown -R www-data:www-data /var/www/html/DVWA
chmod -R 755 /var/www/html/DVWA
chmod -R 777 /var/www/html/DVWA/hackable/uploads
chmod -R 777 /var/www/html/DVWA/config
check "Permissions DVWA"

systemctl enable apache2 mysql
systemctl restart apache2 mysql
check "Apache dan MySQL restart"

# ============================================================
log "4/7 - Setup Suricata IDS"
# ============================================================

# Auto-detect interface jaringan aktif.
# AMI Ubuntu lama: eth0, AMI baru: ens5 atau enX0.
# Hardcode eth0 -> Suricata tidak bisa capture traffic sama sekali.
DEFAULT_IFACE=$(ip -o -4 route show to default | awk '{print $5}')
echo "Interface terdeteksi: $DEFAULT_IFACE"

# HOME_NET = "any": monitor SEMUA traffic masuk termasuk dari IP publik attacker
# EXTERNAL_NET = "any": wajib diset kalau HOME_NET = "any",
# karena "!any" = tidak ada -> Suricata error/crash
sed -i 's/HOME_NET:.*/HOME_NET: "any"/' /etc/suricata/suricata.yaml
sed -i 's/EXTERNAL_NET:.*"!$HOME_NET".*/EXTERNAL_NET: "any"/' \
    /etc/suricata/suricata.yaml
sed -i "s/interface: eth0/interface: $DEFAULT_IFACE/g" \
    /etc/suricata/suricata.yaml
sed -i "s/- interface: eth0/- interface: $DEFAULT_IFACE/g" \
    /etc/suricata/suricata.yaml

# Update rules dari Emerging Threats
# || true: kalau timeout tidak membatalkan seluruh proses
suricata-update || true
check "Suricata rules update"

# Custom rules untuk deteksi 3 jenis serangan lab
mkdir -p /etc/suricata/rules
cat > /etc/suricata/rules/lab-custom.rules << 'RULES'
# Custom rules - Automated Cloud Intrusion Detection Lab

# Port scanning: 15+ SYN packet dari satu IP dalam 10 detik
alert tcp any any -> any any (msg:"LAB - Port Scan Detected"; flags:S; threshold: type both, track by_src, count 15, seconds 10; sid:9000001; rev:1;)

# SSH brute force: 5+ koneksi ke port 22 dalam 60 detik
alert tcp any any -> any 22 (msg:"LAB - SSH Brute Force Attempt"; threshold: type both, track by_src, count 5, seconds 60; sid:9000002; rev:1;)

# SQL injection - UNION SELECT
alert http any any -> any any (msg:"LAB - SQL Injection UNION SELECT"; flow:to_server,established; content:"UNION"; nocase; content:"SELECT"; nocase; http_uri; sid:9000003; rev:1;)

# SQL injection - OR 1=1
alert http any any -> any any (msg:"LAB - SQL Injection OR 1=1"; flow:to_server,established; content:"OR 1=1"; nocase; http_uri; sid:9000004; rev:1;)

# sqlmap user-agent - paling reliable untuk deteksi sqlmap
alert http any any -> any any (msg:"LAB - sqlmap Scanner Detected"; flow:to_server,established; content:"sqlmap"; nocase; http_header; sid:9000005; rev:1;)

# nmap HTTP script scanner
alert http any any -> any any (msg:"LAB - Nmap HTTP Script Detected"; flow:to_server,established; content:"Nmap Scripting Engine"; http_header; sid:9000006; rev:1;)

# HTTP brute force: 20+ request dari satu IP dalam 10 detik
alert http any any -> any any (msg:"LAB - HTTP Brute Force Detected"; flow:to_server,established; threshold: type both, track by_src, count 20, seconds 10; sid:9000007; rev:1;)
RULES

# Daftarkan custom rules ke suricata.yaml (cek duplikat dulu)
if ! grep -q "lab-custom.rules" /etc/suricata/suricata.yaml; then
    sed -i '/rule-files:/a\  - lab-custom.rules' /etc/suricata/suricata.yaml
fi

# Validasi config sebelum restart
suricata -T -c /etc/suricata/suricata.yaml 2>&1 | tail -3 || true

systemctl enable suricata
systemctl restart suricata
sleep 3
check "Suricata IDS start"

# ============================================================
log "5/7 - Install CloudWatch Agent"
# ============================================================
cd /tmp
wget -q https://s3.amazonaws.com/amazoncloudwatch-agent/ubuntu/amd64/latest/amazon-cloudwatch-agent.deb
dpkg -i -E amazon-cloudwatch-agent.deb
check "CloudWatch Agent install"

# 3 log yang dikirim ke CloudWatch:
# - eve.json   : alert Suricata (serangan terdeteksi)
# - auth.log   : SSH login attempts (brute force)
# - access.log : HTTP requests (sqlmap requests)
cat > /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json << 'CWCONFIG'
{
  "logs": {
    "logs_collected": {
      "files": {
        "collect_list": [
          {
            "file_path": "/var/log/suricata/eve.json",
            "log_group_name": "ids-lab-suricata-logs",
            "log_stream_name": "{instance_id}",
            "timestamp_format": "%Y-%m-%dT%H:%M:%S"
          },
          {
            "file_path": "/var/log/auth.log",
            "log_group_name": "ids-lab-auth-logs",
            "log_stream_name": "{instance_id}"
          },
          {
            "file_path": "/var/log/apache2/access.log",
            "log_group_name": "ids-lab-apache-logs",
            "log_stream_name": "{instance_id}"
          }
        ]
      }
    }
  }
}
CWCONFIG

/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
    -a fetch-config -m ec2 -s \
    -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json
check "CloudWatch Agent start"

# ============================================================
log "6/7 - Auto setup database DVWA"
# ============================================================
# Tunggu Apache benar-benar ready
sleep 5

# Hit endpoint setup.php untuk create database otomatis
# Tanpa ini user masih perlu klik "Create/Reset Database" manual di browser
# Simulasi klik tombol via curl dengan CSRF token
SETUP_PAGE=$(curl -s -c /tmp/dvwa_cookies.txt \
    "http://127.0.0.1/DVWA/setup.php")

# Ambil CSRF token dari halaman setup
USER_TOKEN=$(echo "$SETUP_PAGE" | \
    grep -o "user_token.*value='[^']*'" | \
    grep -o "value='[^']*'" | \
    sed "s/value='//;s/'//")

if [ -n "$USER_TOKEN" ]; then
    curl -s -b /tmp/dvwa_cookies.txt \
        -d "create_db=Create+%2F+Reset+Database&user_token=${USER_TOKEN}" \
        "http://127.0.0.1/DVWA/setup.php" > /dev/null
    ok "Database DVWA di-setup otomatis"
else
    fail "Tidak bisa ambil CSRF token - setup database manual via browser"
fi

rm -f /tmp/dvwa_cookies.txt

# ============================================================
log "7/7 - Status akhir"
# ============================================================
echo ""
echo "--- SERVICE STATUS ---"
echo "Apache    : $(systemctl is-active apache2)"
echo "MySQL     : $(systemctl is-active mysql)"
echo "Suricata  : $(systemctl is-active suricata)"
echo "CW Agent  : $(systemctl is-active amazon-cloudwatch-agent)"
echo ""
echo "--- SYSTEM ---"
echo "Interface : $DEFAULT_IFACE"
free -h | grep Mem
echo ""
echo "--- AKSES ---"
echo "DVWA Login : http://<PUBLIC_IP>/DVWA/login.php"
echo "Username   : admin"
echo "Password   : password"
echo ""
echo "--- VERIFIKASI ---"
echo "SSH ke EC2 lalu cek: sudo tail -f /var/log/suricata/eve.json"
echo ""
echo "Bootstrap SELESAI: $(date)"
