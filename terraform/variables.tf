variable "region" {
  description = "Region AWS Learner Lab (biasanya terkunci ke us-east-1, cek dulu di console)"
  type        = string
  default     = "us-east-1"
}

variable "instance_type" {
  description = "Tipe EC2. Pakai t3 small biar masuk free tier dan ringan untuk budget Learner Lab"
  type        = string
  default     = "t3.small"
}

variable "lab_instance_profile" {
  description = "Nama instance profile bawaan Learner Lab. Cek di EC2 console > Roles, biasanya 'LabInstanceProfile'"
  type        = string
  default     = "LabInstanceProfile"
}

variable "public_key_path" {
  description = "Path ke public key SSH lokal yang akan di-import ke AWS"
  type        = string
  default     = "~/.ssh/ids-lab-key.pub"
}
