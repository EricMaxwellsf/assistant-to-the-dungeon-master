# Infraestrutura em cloud e on-premises com Terraform

## Objetivo

Padronizar o provisionamento da plataforma em duas opções:

- AWS, para implantação em cloud;
- on-premises, para desenvolvimento, estudo e execução local.

Os módulos Terraform definem responsabilidades e contratos. O projeto implementará
primeiro o modo local e manterá AWS como opção futura para `staging` e `prod`.

```mermaid
flowchart TD
  U[Usuarios] --> DNS[DNS publico]
  DNS --> LB[Load balancer]
  LB --> ING[Ingress Kubernetes]

  ING --> API[RAG API - Go]
  ING --> WEB[Web opcional]

  API --> NEO[(Neo4j)]
  API --> PG[(PostgreSQL)]
  API --> REDIS[(Redis)]
  API --> OLL[Ollama]

  WORK[Ingestion Worker - Python] --> NEO
  WORK --> PG
  WORK --> OLL
  WORK --> OBJ[Object storage]

  MON[Observabilidade] --> API
  MON --> WORK
  MON --> NEO
  MON --> PG
```

## Estrutura

```text
infrastructure/
├── environments/
│   ├── dev/
│   ├── staging/
│   └── prod/
├── modules/
│   ├── network/
│   ├── kubernetes/
│   ├── postgres/
│   ├── neo4j/
│   ├── redis/
│   ├── ollama/
│   ├── object-storage/
│   ├── secrets/
│   ├── observability/
│   └── applications/
└── providers/
    ├── aws/
    ├── azure/
    └── gcp/
```

AWS é o provedor ativo por padrão. Nenhum recurso externo é criado por apenas
executar `terraform validate`; `terraform apply` exige credenciais AWS válidas,
perfil selecionado e revisão explícita do plano.

## Fluxo de execução

```mermaid
flowchart LR
  C[Commit] --> F[fmt]
  F --> V[validate]
  V --> P[plan]
  P --> R[Aprovacao]
  R --> A[apply]
  A --> H[Deploy Helm]
  H --> S[Smoke tests]
  S --> G[Teste RAG]
```

### PR

- `terraform fmt -check -recursive`
- `terraform validate`
- `tflint`
- `checkov` ou `tfsec`
- `terraform plan`
- revisão da alteração de rede e segurança

### Merge

- aprovações obrigatórias;
- `terraform apply` no ambiente;
- deploy Helm;
- health check;
- teste RAG;
- rollback definido.

## Backend remoto

Cada ambiente usa um state separado, com:

- criptografia;
- versionamento;
- locking;
- retenção;
- acesso restrito;
- auditoria;
- MFA para operadores privilegiados.

Nunca use um único state entre `dev`, `staging` e `prod`.

## Módulos

### network

Cria rede privada com subnets públicas e privadas, NAT, regras de acesso, DNS
privado e CIDR do Kubernetes.

PostgreSQL, Neo4j, Redis e object storage não devem receber IP público.

### kubernetes

Cria o cluster gerenciado, node pools, storage classes, ingress, DNS e identidade
de workloads.

Node pools previstos:

- general: API e Redis;
- ingestion: workers Python;
- gpu: Ollama;
- data: bancos persistentes, quando executados no cluster.

### postgres

Mantém documentos operacionais, jobs, usuários, campanhas, histórico e auditoria.

Para produção:

- banco gerenciado;
- backup automático;
- replica ou HA;
- endpoint privado;
- encryption;
- credential rotation;
- alarmes.

### neo4j

Mantém o grafo semântico e os embeddings.

No MVP local em cloud:

- uma instância standalone;
- armazenamento persistente;
- snapshot externo;
- acesso somente pela rede privada;
- modelo e dimensão versionados.

No cenário Enterprise:

- cluster ou core servers;
- read replicas quando justificadas;
- operação e testes de restore.

### redis

Executa fila de ingestão, locks e cache temporário.

Redis não é sistema de registro. Jobs e resultados duráveis são persistidos no
PostgreSQL.

### ollama

Hospeda embeddings e geração.

O módulo separa:

- storage dos modelos;
- node pool GPU;
- limites de CPU e memória;
- readiness e liveness;
- autoscaling baseado em métricas observáveis.

A versão da imagem e dos modelos deve ser fixa.

### object-storage

Guarda PDFs, Markdown, DOCX, OCR e arquivos originais.

Requisitos:

- bucket privado;
- encryption;
- versionamento;
- lifecycle;
- service account dedicada;
- endpoint privado;
- auditoria.

### secrets

Integra um secret manager ao Kubernetes.

Não coloque passwords ou API keys em:

- `.tfvars`;
- logs;
- output;
- Git;
- Dockerfile;
- variável de ambiente versionada.

### observability

Provisiona métricas, logs, traces e alertas.

Métricas mínimas:

- `questions_total`;
- `question_latency_seconds`;
- `retrieval_latency_seconds`;
- `generation_latency_seconds`;
- `retrieved_chunks`;
- `answer_citations`;
- `neo4j_query_latency_seconds`;
- `ingestion_jobs_total`;
- `ingestion_job_duration_seconds`;
- `ingestion_failures_total`;
- `document_chunks_total`;
- `embedding_errors_total`.

### applications

Deploya a API Go, worker Python e Ollama por Helm ou manifestos Kubernetes.

## Ambientes

### dev

- menor custo;
- uma réplica por serviço;
- Neo4j standalone;
- PostgreSQL pequeno;
- Ollama CPU ou GPU limitada;
- backups simples;
- sem HA.

### staging

- topologia semelhante à produção;
- dados anonimizados;
- duas replicas da API;
- testes de carga;
- restore testado;
- credenciais isoladas.

### prod

- multi-AZ;
- PostgreSQL gerenciado ou HA;
- Neo4j standalone ou Enterprise conforme requisito;
- Redis HA;
- Ollama dedicado;
- ingress, TLS e WAF;
- backup e restore;
- monitoramento e alertas;
- pelo menos duas replicas da API.

## Implementação por provedores

| Recurso | AWS | Azure | GCP |
|---|---|---|---|
| Kubernetes | EKS | AKS | GKE |
| PostgreSQL | RDS/Aurora | Azure Database for PostgreSQL | Cloud SQL |
| Secret | Secrets Manager | Key Vault | Secret Manager |
| Object storage | S3 | Blob Storage | Cloud Storage |
| DNS | Route 53 | Azure DNS | Cloud DNS |
| Observabilidade | CloudWatch + Prometheus | Azure Monitor + Prometheus | Cloud Operations |

A implementação específica entra em `infrastructure/providers/<cloud>`. A
arquitetura base continua no mesmo nível de módulos.

## Implementação em fases

### Fase 1

- rede privada;
- Kubernetes;
- PostgreSQL;
- Neo4j standalone;
- Redis;
- Ollama;
- object storage;
- secrets;
- ingress;
- backup básico.

### Fase 2

- CI/CD;
- observabilidade;
- private endpoints;
- autoscaling;
- restore testado;
- políticas de rede;
- alarmes.

### Fase 3

- PostgreSQL HA;
- Neo4j cluster quando necessário;
- Redis HA;
- workers separados por capacidade;
- reranker dedicado;
- disaster recovery.

## Próxima decisão necessária

Escolher AWS, Azure ou GCP. Depois disso são implementados os providers, os
backends remotos e os módulos concretos no mesmo formato desta estrutura.
