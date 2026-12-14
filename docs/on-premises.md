# Arquitetura on-premises

## Objetivo

Esta é a implantação padrão para desenvolvimento e estudo. Ela deve funcionar
sem conta cloud e sem cobrança por serviços gerenciados.

## Primeira fase: Docker Compose

```mermaid
flowchart LR
  U[Usuario] --> API[RAG API Go]
  API --> NEO[(Neo4j)]
  API --> PG[(PostgreSQL)]
  API --> REDIS[(Redis)]
  API --> OLL[Ollama]
  WORK[Worker Python] --> NEO
  WORK --> PG
  WORK --> REDIS
  WORK --> OLL
  WORK --> FS[Volumes locais ou MinIO]
```

Compose recomendado:

- `rag-api`;
- `rag-ingestion`;
- `neo4j`;
- `postgres`;
- `redis`;
- `ollama`;
- `minio`;
- `prometheus`;
- `grafana`.

MinIO pode começar como volume local ou não ser instalado no primeiro MVP.

## Segunda fase: K3s

```text
K3s
├── Deployment: rag-api
├── Deployment: rag-ingestion
├── Deployment: ollama
├── StatefulSet: neo4j
├── StatefulSet: postgres
├── StatefulSet: redis
├── PVC: neo4j-data
├── PVC: postgres-data
├── PVC: ollama-models
├── PVC: redis-data
├── PVC: documents
├── Ingress: nginx
├── Prometheus
└── Grafana
```

Opções Kubernetes locais:

- K3d para clusters de containers;
- Kind para CI;
- MicroK8s para workstation;
- K3s para servidor físico.

## Requisitos mínimos

### Desenvolvimento em workstation

- Linux ou Docker Desktop;
- 16 GB RAM;
- 500 GB SSD;
- Ollama em CPU ou GPU;
- uma instância de cada banco.

### MVP local

- servidor Linux;
- 32-64 GB RAM;
- 1 TB SSD;
- CPU moderna;
- GPU NVIDIA opcional;
- UPS;
- backup externo.

### Multiusuário

- três nós;
- node pool para aplicações;
- node pool para dados;
- node pool para Ollama;
- storage replicado;
- PostgreSQL HA;
- Redis HA;
- Neo4j standalone ou Enterprise conforme disponibilidade.

## Storage

Use PVC para o estado persistente:

```text
Neo4j data
PostgreSQL data
Redis data
Ollama models
Documentos originais
Backups
Logs
```

Recomendações:

- Longhorn para réplica local;
- storage local rápido para Neo4j;
- backup externo do Neo4j;
- dump externo do PostgreSQL;
- cópia dos modelos Ollama;
- retenção e teste de restore.

Não use volume temporário para dados definitivos.

## Ollama

Sem GPU:

- um modelo menor;
- quantização;
- uma replica;
- menor concorrência.

Com GPU NVIDIA:

- instale drivers e runtime;
- use device plugin;
- reserve a GPU no Kubernetes;
- mantenha Ollama em node dedicado;
- monitore VRAM e latência.

## Rede e segurança

- não exponha Neo4j, PostgreSQL, Redis ou Ollama publicamente;
- use VPN ou rede interna;
- aplique RBAC;
- criptografe secrets em Vault ou Sealed Secrets;
- configure firewall;
- use ingress local com TLS;
- mantenha backup fora do cluster;
- registre logs e alterações.

## Terraform local

O ambiente `dev` usa providers locais ou Kubernetes/Helm:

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

provider "kubernetes" {
  config_path = "~/.kube/config"
}
```

O backend local pode ser usado em workstation:

```hcl
terraform {
  backend "local" {}
}
```

Em uso compartilhado, use MinIO com backend S3-compatible ou outro backend remoto
que suporte locking.

## Backups

- snapshot diário do Neo4j;
- backup lógico ou físico do PostgreSQL;
- backup dos documentos originais;
- export dos modelos ou pasta Ollama;
- backup do estado Terraform;
- restore testado mensalmente;
- cópia externa fora do servidor principal.

## Próximos passos

1. criar Docker Compose;
2. implementar a API Go;
3. implementar o worker Python;
4. integrar Neo4j, PostgreSQL e Redis;
5. integrar Ollama;
6. testar ingestão e consultas;
7. migrar para K3s;
8. criar Helm charts;
9. validar backup e restore;
10. considerar AWS somente depois de validar o ambiente local.
