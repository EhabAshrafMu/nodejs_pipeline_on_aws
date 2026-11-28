# Variables
variable "region" {
  type = string
}

variable "vpc_cidr" {
  type = string
}

variable "public_subnet_cidr" {
  type = string
}

variable "private_subnet_cidr" {
  type = string
}

variable "instance_type" {
  type = string
}

variable "project_tag" {
  type = string
}

variable "allowed_ssh_cidr" {
  description = "CIDR allowed to SSH into the bastion. Set this to your office or Jenkins IP (x.x.x.x/32)."
  type        = string
  default     = "0.0.0.0/0"
}

