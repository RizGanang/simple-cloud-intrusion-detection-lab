#!/bin/bash
# Bootstrap script - jalan otomatis saat EC2 pertama kali boot.
# Log lengkap ada di: /var/log/bootstrap.log

exec > /var/log/bootstrap.log 2>&1
set -x

log() { echo ""; echo "===== $1 ====="; echo ""; }

# ── 0. Swap 2GB ─────────────────────────────────────────────
# t2.micro hanya 1GB RAM. Tanpa swap, MySQL bisa di-kill OS saat load tinggi.
log "SWAP"
fallocate -l 2G /swapfile
chmod 600 /swapfile
mkswap /swapfile
swapon /swapfile
echo '/swapfile none swap sw 0 0' >> /etc/fstab

# ── 1. Update & install ──────────────────────────────────────
log "INSTALL"
apt-get update -y
export DEBIAN_FRONTEND=noninteractive
apt-get install -y \
    apache2 mysql-server \
    php php-mysqli php-gd php-xml php-mbstring libapache2-mod-php \
    git curl wget unzip jq \
    suricata

# ── 2. DVWA v2.3 ─────────────────────────────────────────────
# Versi 2.3 dipilih karena kompatibel dengan MySQL 8.0 Ubuntu 22.04
# setelah patch manual di bawah ini.
log "DVWA"
cd /var/www/html
rm -f index.html
git clone --branch 2.3 https://github.com/digininja/DVWA.git

# Config database
cat > /var/www/html/DVWA/config/config.inc.php << 'CONF'
<?php
$_DVWA = array();
$_DVWA[ 'db_server' ]   = '127.0.0.1';
$_DVWA[ 'db_database' ] = 'dvwa';
$_DVWA[ 'db_user' ]     = 'dvwa';
$_DVWA[ 'db_password' ] = 'dvwapassword123';
$_DVWA[ 'db_port' ]     = '3306';
$_DVWA[ 'SQLI_DB' ]     = 'MySQL';
$_DVWA[ 'default_security_level' ] = 'low';
$_DVWA[ 'recaptcha_public_key' ]   = '';
$_DVWA[ 'recaptcha_private_key' ]  = '';
?>
CONF

# Fix 1: ALTER TABLE syntax tidak kompatibel dengan MySQL 8.0
sed -i 's/ADD COLUMN IF NOT EXISTS role/ADD COLUMN role/g' \
    /var/www/html/DVWA/dvwa/includes/DBMS/MySQL.php
sed -i 's/ADD COLUMN IF NOT EXISTS account_enabled/ADD COLUMN account_enabled/g' \
    /var/www/html/DVWA/dvwa/includes/DBMS/MySQL.php

# Fix 2: $DBMS tidak ter-inisialisasi sebelum dipakai (bug DVWA v2.3)
DBMS_LINE=$(grep -n "if( \$DBMS == 'MySQL' )" \
    /var/www/html/DVWA/dvwa/includes/dvwaPage.inc.php | head -1 | cut -d: -f1)
[ -n "$DBMS_LINE" ] && sed -i "${DBMS_LINE}i\\\$DBMS = dvwaSQLiDBGet();" \
    /var/www/html/DVWA/dvwa/includes/dvwaPage.inc.php

# Fix 3: Konstanta SQLITE tidak terdefinisi -> harus jadi string 'SQLITE'
sed -i "s/== SQLITE/== 'SQLITE'/g" \
    /var/www/html/DVWA/dvwa/includes/dvwaPage.inc.php

# MySQL setup
# - Buat user di localhost DAN 127.0.0.1 karena PHP kadang pakai socket, kadang TCP
# - mysql_native_password lebih kompatibel dengan PHP mysqli di MySQL 8.0
mysql -e "CREATE DATABASE IF NOT EXISTS dvwa CHARACTER SET utf8mb4;"
mysql -e "DROP USER IF EXISTS 'dvwa'@'localhost'; DROP USER IF EXISTS 'dvwa'@'127.0.0.1';"
mysql -e "CREATE USER 'dvwa'@'localhost' IDENTIFIED WITH mysql_native_password BY 'dvwapassword123';"
mysql -e "CREATE USER 'dvwa'@'127.0.0.1' IDENTIFIED WITH mysql_native_password BY 'dvwapassword123';"
mysql -e "GRANT ALL PRIVILEGES ON dvwa.* TO 'dvwa'@'localhost';"
mysql -e "GRANT ALL PRIVILEGES ON dvwa.* TO 'dvwa'@'127.0.0.1';"
mysql -e "FLUSH PRIVILEGES;"

chown -R www-data:www-data /var/www/html/DVWA
chmod -R 755 /var/www/html/DVWA
chmod -R 777 /var/www/html/DVWA/hackable/uploads
chmod -R 777 /var/www/html/DVWA/config

systemctl enable apache2 mysql
systemctl restart apache2 mysql

# ── 3. Suricata IDS ──────────────────────────────────────────
log "SURICATA"

# Auto-detect nama interface jaringan (eth0 / ens5 / enX0 tergantung AMI)
IFACE=$(ip -o -4 route show to default | awk '{print $5}')
echo "Interface: $IFACE"

sed -i 's/HOME_NET:.*/HOME_NET: "any"/' /etc/suricata/suricata.yaml
sed -i 's/EXTERNAL_NET:.*"!$HOME_NET".*/EXTERNAL_NET: "any"/' /etc/suricata/suricata.yaml
sed -i "s/interface: eth0/interface: $IFACE/g" /etc/suricata/suricata.yaml
sed -i "s/- interface: eth0/- interface: $IFACE/g" /etc/suricata/suricata.yaml

suricata-update || true

# Custom rules - mendeteksi 3 jenis serangan yang kita simulasikan
mkdir -p /etc/suricata/rules
cat > /etc/suricata/rules/lab.rules << 'RULES'
# Deteksi port scanning - 15+ koneksi SYN dari satu IP dalam 10 detik
alert tcp any any -> any any (msg:"SCAN - Port Scan Detected"; flags:S; threshold: type both, track by_src, count 15, seconds 10; sid:9001; rev:1;)

# Deteksi brute force SSH - 5+ koneksi ke port 22 dalam 60 detik
alert tcp any any -> any 22 (msg:"BRUTE - SSH Brute Force"; threshold: type both, track by_src, count 5, seconds 60; sid:9002; rev:1;)

# Deteksi sqlmap - selalu kirim user-agent khas ini di setiap request
alert http any any -> any any (msg:"SQLI - sqlmap Tool Detected"; flow:to_server,established; content:"sqlmap"; nocase; http_header; sid:9003; rev:1;)

# Deteksi UNION SELECT - teknik SQL injection paling umum
alert http any any -> any any (msg:"SQLI - UNION SELECT Attempt"; flow:to_server,established; content:"UNION"; nocase; content:"SELECT"; nocase; http_uri; sid:9004; rev:1;)

# Deteksi nmap HTTP script
alert http any any -> any any (msg:"SCAN - Nmap HTTP Script"; flow:to_server,established; content:"Nmap Scripting Engine"; http_header; sid:9005; rev:1;)
RULES

grep -q "lab.rules" /etc/suricata/suricata.yaml || \
    sed -i '/rule-files:/a\  - lab.rules' /etc/suricata/suricata.yaml

suricata -T -c /etc/suricata/suricata.yaml 2>&1 | tail -3 || true
systemctl enable suricata
systemctl restart suricata
sleep 3

# ── 4. CloudWatch Agent ──────────────────────────────────────
log "CLOUDWATCH"
cd /tmp
wget -q https://s3.amazonaws.com/amazoncloudwatch-agent/ubuntu/amd64/latest/amazon-cloudwatch-agent.deb
dpkg -i -E amazon-cloudwatch-agent.deb

cat > /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json << 'CW'
{
  "logs": {
    "logs_collected": {
      "files": {
        "collect_list": [
          {
            "file_path": "/var/log/suricata/eve.json",
            "log_group_name": "ids-lab-suricata",
            "log_stream_name": "{instance_id}"
          },
          {
            "file_path": "/var/log/auth.log",
            "log_group_name": "ids-lab-auth",
            "log_stream_name": "{instance_id}"
          },
          {
            "file_path": "/var/log/apache2/access.log",
            "log_group_name": "ids-lab-apache",
            "log_stream_name": "{instance_id}"
          }
        ]
      }
    }
  }
}
CW

/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
    -a fetch-config -m ec2 -s \
    -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json

# ── 5. Auto-setup database DVWA ──────────────────────────────
log "DVWA DATABASE SETUP"
sleep 5
# Ambil token CSRF lalu submit form setup database otomatis
COOKIE_JAR=$(mktemp)
curl -s -c "$COOKIE_JAR" "http://127.0.0.1/DVWA/setup.php" > /dev/null
TOKEN=$(curl -s -b "$COOKIE_JAR" "http://127.0.0.1/DVWA/setup.php" \
    | grep -o "user_token.*value='[^']*'" | grep -o "value='[^']*'" \
    | sed "s/value='//;s/'//")
[ -n "$TOKEN" ] && curl -s -b "$COOKIE_JAR" \
    -d "create_db=Create+%2F+Reset+Database&user_token=$TOKEN" \
    "http://127.0.0.1/DVWA/setup.php" > /dev/null && echo "DVWA DB: OK"
rm -f "$COOKIE_JAR"

# ── 6. Status akhir ──────────────────────────────────────────
log "SELESAI"
echo "Apache    : $(systemctl is-active apache2)"
echo "MySQL     : $(systemctl is-active mysql)"
echo "Suricata  : $(systemctl is-active suricata)"
echo "CWAgent   : $(systemctl is-active amazon-cloudwatch-agent)"
echo "Interface : $IFACE"
echo "Selesai   : $(date)"
