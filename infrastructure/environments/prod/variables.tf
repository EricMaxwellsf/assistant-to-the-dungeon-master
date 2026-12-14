variable "project" {
  type    = string
  default = "assistant-to-the-dungeon-master"
}

variable "environment" {
  type    = string
  default = "prod"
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
  default = "medium"
}

variable "postgres_backup_retention_days" {
  type    = number
  default = 30
}

variable "neo4j_standalone" {
  type    = bool
  default = true
}

variable "neo4j_data_volume_gib" {
  type    = number
  default = 200
}

variable "ollama_model_storage_gib" {
  type    = number
  default = 500
}

variable "rag_api_image" {
  type = string
}

variable "ingestion_image" {
  type = string
}
