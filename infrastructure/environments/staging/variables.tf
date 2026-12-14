variable "project" {
  type    = string
  default = "assistant-to-the-dungeon-master"
}

variable "environment" {
  type    = string
  default = "staging"
}

variable "region" {
  type    = string
  default = "us-east-1"
}

variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "aws_profile" {
  type    = string
  default = ""
}

variable "postgres_instance_class" {
  type    = string
  default = "small"
}

variable "postgres_backup_retention_days" {
  type    = number
  default = 14
}

variable "neo4j_data_volume_gib" {
  type    = number
  default = 50
}

variable "ollama_gpu_enabled" {
  type    = bool
  default = true
}

variable "ollama_model_storage_gib" {
  type    = number
  default = 200
}

variable "rag_api_image" {
  type = string
}

variable "ingestion_image" {
  type = string
}
