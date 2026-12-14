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
  description = "Local region label retained for interface consistency."
  default     = "local"
}

variable "kubeconfig_path" {
  type        = string
  description = "Path to the local Kubernetes kubeconfig."
  default     = "~/.kube/config"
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
