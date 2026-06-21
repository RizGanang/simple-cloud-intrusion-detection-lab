output "target_public_ip" {
  description = "IP publik EC2 target - dipakai untuk SSH, akses DVWA, dan target serangan"
  value       = aws_instance.target.public_ip
}

output "target_instance_id" {
  description = "Instance ID - dipakai untuk cek CloudWatch Logs / console"
  value       = aws_instance.target.id
}

output "ssh_command" {
  description = "Command siap pakai untuk SSH ke target"
  value       = "ssh -i ~/.ssh/ids-lab-key ubuntu@${aws_instance.target.public_ip}"
}

output "dvwa_url" {
  description = "URL untuk akses DVWA setelah instance selesai bootstrap (tunggu 2-3 menit)"
  value       = "http://${aws_instance.target.public_ip}/DVWA/setup.php"
}
