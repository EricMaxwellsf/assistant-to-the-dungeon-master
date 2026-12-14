output "private_host" {
  value = "ollama.${var.kubernetes_namespace}.svc"
}
