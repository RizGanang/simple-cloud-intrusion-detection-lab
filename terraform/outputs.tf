output "target_ip" {
  description = "IP publik EC2 target"
  value       = aws_instance.target.public_ip
}

output "ssh_command" {
  description = "Command SSH siap pakai"
  value       = "ssh -i ~/.ssh/ids-lab-key ubuntu@${aws_instance.target.public_ip}"
}

output "dvwa_url" {
  description = "URL DVWA (tunggu 5 menit setelah apply)"
  value       = "http://${aws_instance.target.public_ip}/DVWA/login.php"
}
