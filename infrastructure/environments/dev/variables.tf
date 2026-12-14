variable "project" {
  type        = string
  description = "Project name used by every Terraform module."
  default     = "assistant-to-the-dungeon-master"
}

variable "environment" {
  type        = string
  description = "Environment name."
  default     = "dev"
}

variable "region" {
  type        = string
  description = "Cloud region. Its valid values depend on the selected provider."
  default     = "us-east-1"
}

variable "aws_region" {
  type        = string
  description = "AWS region used for the dev environment."
  default     = "us-east-1"
}

variable "aws_profile" {
  type        = string
  description = "Optional AWS CLI profile. Leave empty to use the default credential chain."
  default     = ""
}

variable "postgres_instance_class" {
  type        = string
  description = "PostgreSQL instance class or equivalent size."
  default     = "small"
}

variable "postgres_backup_retention_days" {
  type        = number
  description = "PostgreSQL backup retention period."
  default     = 7
}

variable "neo4j_data_volume_gib" {
  type        = number
  description = "Persistent storage size for Neo4j."
  default     = 20
}

variable "ollama_gpu_enabled" {
  type        = bool
  description = "Whether Ollama uses a GPU node pool."
  default     = false
}

variable "ollama_model_storage_gib" {
  type        = number
  description = "Persistent storage size for Ollama models."
  default     = 100
}

variable "rag_api_image" {
  type        = string
  description = "Immutable image reference for the Go RAG API."
  default     = ""
}

variable "ingestion_image" {
  type        = string
  description = "Immutable image reference for the Python ingestion worker."
  default     = ""
}
