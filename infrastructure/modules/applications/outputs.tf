output "rag_api_service" {
  value = "rag-api.${var.kubernetes_namespace}.svc"
}
