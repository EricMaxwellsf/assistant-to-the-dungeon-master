# Local implementation

Esta implementação é o alvo padrão para desenvolvimento e estudo.

## Docker Compose

O primeiro ambiente usa Compose sem Terraform:

- API Go;
- worker Python;
- Neo4j;
- PostgreSQL;
- Redis;
- Ollama;
- volumes locais;
- MinIO opcional;
- Prometheus/Grafana opcionais.

## Kubernetes local

O ambiente Kubernetes usa:

- K3s, K3d, Kind ou MicroK8s;
- Kubernetes provider;
- Helm provider;
- Ingress Nginx;
- Longhorn ou storage local;
- Prometheus e Grafana;
- Loki opcional.

## Providers Terraform

```hcl
terraform {
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.38"
    }

    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
  }
}
```

Não execute Terraform local para criar a infraestrutura antes de estabilizar os
serviços no Compose. Docker Compose acelera o ciclo de estudo e debug.

## Backend

Use backend local em workstation:

```hcl
terraform {
  backend "local" {}
}
```

Para uso compartilhado, use MinIO como backend S3-compatible ou outro backend
com locking.
