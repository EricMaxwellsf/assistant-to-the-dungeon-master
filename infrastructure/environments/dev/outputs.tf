output "api_internal_service" {
  description = "Internal service name for the RAG API."
  value       = module.applications.rag_api_service
}

output "neo4j_internal_host" {
  description = "Private network host for Neo4j."
  value       = module.neo4j.private_host
}

output "postgres_internal_host" {
  description = "Private network host for PostgreSQL."
  value       = module.postgres.private_host
}
