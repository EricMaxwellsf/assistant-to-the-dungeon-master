variable "project" {
  type = string
}

variable "environment" {
  type = string
}

variable "kubernetes_namespace" {
  type = string
}

variable "rag_api_image" {
  type = string
}

variable "ingestion_image" {
  type = string
}

variable "postgres_host" {
  type = string
}

variable "neo4j_host" {
  type = string
}

variable "redis_host" {
  type = string
}

variable "ollama_host" {
  type = string
}

variable "object_storage_uri" {
  type = string
}
