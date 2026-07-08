#!/bin/bash
# ============================================================
# aws_credentials_setup.sh
# Jalankan ini SETIAP KALI sesi Learner Lab baru dimulai.
# Script ini mengatur kredensial AWS dan region sekaligus.
#
# Cara pakai:
#   bash aws_credentials_setup.sh
# ============================================================

echo ""
echo "=== SETUP AWS LEARNER LAB CREDENTIALS ==="
echo ""
echo "Buka AWS Academy -> Start Lab -> AWS Details -> Show"
echo "Copy 3 nilai berikut:"
echo ""

read -p "aws_access_key_id     : " KEY_ID
read -p "aws_secret_access_key : " SECRET_KEY
read -s -p "aws_session_token     : " SESSION_TOKEN
echo ""

mkdir -p ~/.aws

# Tulis credentials
cat > ~/.aws/credentials << CREDS
[default]
aws_access_key_id = $KEY_ID
aws_secret_access_key = $SECRET_KEY
aws_session_token = $SESSION_TOKEN
CREDS

# Tulis config region
cat > ~/.aws/config << CONF
[default]
region = us-east-1
output = json
CONF

echo ""
echo "Verifikasi koneksi..."
IDENTITY=$(aws sts get-caller-identity 2>&1)

if echo "$IDENTITY" | grep -q "UserId"; then
    echo "[OK] Koneksi berhasil!"
    echo "$IDENTITY" | grep -E "UserId|Account"
else
    echo "[GAGAL] Cek ulang credentials yang dimasukkan"
    echo "$IDENTITY"
fi
