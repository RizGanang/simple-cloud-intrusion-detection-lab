variable "region" {
  description = "AWS region. Learner Lab biasanya terkunci ke us-east-1."
  type        = string
  default     = "us-east-1"
}

variable "instance_type" {
  description = "Tipe EC2. t2.micro masuk free tier."
  type        = string
  default     = "t2.micro"
}

variable "lab_instance_profile" {
  description = "Instance profile bawaan Learner Lab. Cek dengan: aws iam list-instance-profiles"
  type        = string
  default     = "LabInstanceProfile"
}

variable "public_key_path" {
  description = "Path SSH public key di laptop kamu."
  type        = string
  default     = "~/.ssh/ids-lab-key.pub"
}
