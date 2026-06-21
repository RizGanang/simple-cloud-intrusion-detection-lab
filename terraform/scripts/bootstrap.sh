#!/bin/bash
# Bootstrap script - dijalankan otomatis oleh AWS saat EC2 instance boot pertama kali.
# Semua log proses ini bisa dicek di /var/log/cloud-init-output.log jika ada masalah.

set -e
exec > /var/log/bootstrap.log 2>&1

echo "=== [0/6] Membuat Swap Memory (2GB) agar server tidak crash ==="
fallocate -l 2G /swapfile
chmod 600 /swapfile
mkswap /swapfile
swapon /swapfile
echo '/swapfile none swap sw 0 0' | tee -a /etc/fstab

echo "=== [1/6] Update sistem ==="
apt-get update -y
export DEBIAN_FRONTEND=noninteractive

echo "=== [2/6] Install dependencies dasar ==="
apt-get install -y apache2 mysql-server php php-mysqli php-gd libapache2-mod-php \
    git unzip curl suricata jq

echo "=== [3/6] Install dan setup DVWA (target web yang sengaja rentan) ==="
cd /var/www/html
rm -f index.html
git clone https://github.com/digininja/DVWA.git
cd DVWA
cp config/config.inc.php.dist config/config.inc.php
# Perbaikan sintaks array PHP agar tidak Error 500
sed -i "s/'db_user'.*/'db_user' ] = 'dvwa';/" config/config.inc.php
sed -i "s/'db_password'.*/'db_password' ] = 'dvwapassword123';/" config/config.inc.php

# Setup database DVWA
mysql -e "CREATE DATABASE IF NOT EXISTS dvwa;"
mysql -e "CREATE USER IF NOT EXISTS 'dvwa'@'localhost' IDENTIFIED BY 'dvwapassword123';"
mysql -e "GRANT ALL PRIVILEGES ON dvwa.* TO 'dvwa'@'localhost';"
mysql -e "FLUSH PRIVILEGES;"

chown -R www-data:www-data /var/www/html/DVWA
chmod -R 755 /var/www/html/DVWA/hackable/uploads
chmod 666 /var/www/html/DVWA/config/config.inc.php

systemctl enable apache2
systemctl restart apache2
systemctl enable mysql
systemctl restart mysql

echo "=== [4/6] Setup Suricata (IDS) ==="
# HOME_NET "any" supaya Suricata memperhatikan semua traffic masuk
sed -i 's/HOME_NET:.*/HOME_NET: "any"/' /etc/suricata/suricata.yaml

# Perbaiki EXTERNAL_NET agar tidak error (!any) saat HOME_NET diubah menjadi any
sed -i 's/EXTERNAL_NET: "!$HOME_NET"/EXTERNAL_NET: "any"/' /etc/suricata/suricata.yaml

# Ambil nama interface aktif secara otomatis (bisa eth0 atau ens5) lalu ganti di config
DEFAULT_IFACE=$(ip -o -4 route show to default | awk '{print $5}')
sed -i "s/interface: eth0/interface: $DEFAULT_IFACE/g" /etc/suricata/suricata.yaml

# Update rules bawaan
suricata-update || true

systemctl enable suricata
systemctl restart suricata

echo "=== [5/6] Install CloudWatch Agent ==="
cd /tmp
wget -q https://s3.amazonaws.com/amazoncloudwatch-agent/ubuntu/amd64/latest/amazon-cloudwatch-agent.deb
dpkg -i -E amazon-cloudwatch-agent.deb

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

echo "=== [6/6] Selesai. Bootstrap berhasil. ==="
echo "DVWA  : http://<public-ip>/DVWA/setup.php"
echo "Status: tunggu 2-3 menit setelah instance running sebelum mengakses"
