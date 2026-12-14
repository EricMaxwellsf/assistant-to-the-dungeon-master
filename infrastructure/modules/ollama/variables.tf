variable "project" {
  type = string
}

variable "environment" {
  type = string
}

variable "kubernetes_namespace" {
  type = string
}

variable "gpu_enabled" {
  type = bool
}

variable "model_storage_gib" {
  type = number
}
