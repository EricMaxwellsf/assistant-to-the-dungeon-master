variable "project" {
  type = string
}

variable "environment" {
  type = string
}

variable "private_network_id" {
  type = string
}

variable "high_availability" {
  type = bool
}

variable "instance_class" {
  type = string
}

variable "backup_retention_days" {
  type = number
}
