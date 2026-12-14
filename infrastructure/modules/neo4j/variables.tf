variable "project" {
  type = string
}

variable "environment" {
  type = string
}

variable "kubernetes_namespace" {
  type = string
}

variable "storage_class" {
  type = string
}

variable "standalone" {
  type = bool
}

variable "data_volume_gib" {
  type = number
}
