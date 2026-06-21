terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.region
}
# Ambil AMI Ubuntu 22.04 terbaru secara otomatis, jadi tidak perlu hardcode ID
# yang gampang basi/berubah per region dan waktu.
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# Import public key SSH lokal kamu (dibuat manual di Arch Linux via ssh-keygen)
resource "aws_key_pair" "lab_key" {
  key_name   = "ids-lab-key"
  public_key = file(var.public_key_path)
}

# Security group SENGAJA dibuat terbuka (port 22 dan 80 ke 0.0.0.0/0).
# Ini bukan kesalahan -- ini bagian dari skenario lab: target dibuat
# "vulnerable by design" supaya bisa diserang dan dideteksi.
# JANGAN gunakan pola ini di environment production.
resource "aws_security_group" "target_sg" {
  name        = "ids-lab-sg"
  description = "Sengaja terbuka untuk skenario intrusion detection lab"

  ingress {
    description = "SSH - dipakai juga sebagai target brute force simulasi"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTP - DVWA web app"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "ids-lab-sg"
  }
}

resource "aws_instance" "target" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type           = var.instance_type
  key_name                = aws_key_pair.lab_key.key_name
  vpc_security_group_ids  = [aws_security_group.target_sg.id]
  iam_instance_profile    = var.lab_instance_profile
  
  user_data = templatefile("${path.module}/scripts/bootstrap.sh", {})

  root_block_device {
    volume_size = 10
    volume_type = "gp2"
  }

  tags = {
    Name = "ids-lab-target"
  }
}
