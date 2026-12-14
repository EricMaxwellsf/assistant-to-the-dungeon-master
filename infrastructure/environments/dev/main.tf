module "network" {
  source = "../../modules/network"

  project     = var.project
  environment = var.environment
  region      = var.region
}

module "kubernetes" {
  source = "../../modules/kubernetes"

  project     = var.project
  environment = var.environment
  region      = var.region
  network_id  = module.network.network_id
}

module "postgres" {
  source = "../../modules/postgres"

  project               = var.project
  environment           = var.environment
  private_network_id    = module.network.private_network_id
  high_availability     = false
  instance_class        = var.postgres_instance_class
  backup_retention_days = var.postgres_backup_retention_days
}

module "neo4j" {
  source = "../../modules/neo4j"

  project              = var.project
  environment          = var.environment
  kubernetes_namespace = module.kubernetes.namespace
  storage_class        = module.kubernetes.storage_class
  standalone           = true
  data_volume_gib      = var.neo4j_data_volume_gib
}

module "redis" {
  source = "../../modules/redis"

  project            = var.project
  environment        = var.environment
  private_network_id = module.network.private_network_id
  high_availability  = false
}

module "ollama" {
  source = "../../modules/ollama"

  project              = var.project
  environment          = var.environment
  kubernetes_namespace = module.kubernetes.namespace
  gpu_enabled          = var.ollama_gpu_enabled
  model_storage_gib    = var.ollama_model_storage_gib
}

module "object_storage" {
  source = "../../modules/object-storage"

  project     = var.project
  environment = var.environment
  region      = var.region
  private     = true
  versioning  = true
}

module "secrets" {
  source = "../../modules/secrets"

  project              = var.project
  environment          = var.environment
  kubernetes_namespace = module.kubernetes.namespace
}

module "observability" {
  source = "../../modules/observability"

  project              = var.project
  environment          = var.environment
  kubernetes_namespace = module.kubernetes.namespace
}

module "applications" {
  source = "../../modules/applications"

  project              = var.project
  environment          = var.environment
  kubernetes_namespace = module.kubernetes.namespace
  rag_api_image        = var.rag_api_image
  ingestion_image      = var.ingestion_image
  postgres_host        = module.postgres.private_host
  neo4j_host           = module.neo4j.private_host
  redis_host           = module.redis.private_host
  ollama_host          = module.ollama.private_host
  object_storage_uri   = module.object_storage.uri
}
