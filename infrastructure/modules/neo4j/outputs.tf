output "private_host" {
  value = "${var.project}-${var.environment}-neo4j.${var.kubernetes_namespace}.svc"
}
