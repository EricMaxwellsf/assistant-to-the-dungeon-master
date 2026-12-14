# AWS implementation

AWS é a opção cloud futura da solução. On-premises é o padrão atual para
desenvolvimento e estudo.

## Serviços AWS associados

| Componente | Serviço AWS recomendado |
|---|---|
| Kubernetes | Amazon EKS |
| PostgreSQL | Amazon RDS for PostgreSQL |
| Vetor e grafo Neo4j | Neo4j StatefulSet no EKS ou EC2 dedicado |
| Redis | ElastiCache for Redis OSS |
| Ollama | EC2/Auto Scaling GPU ou node group EKS com GPU |
| Storage original | Amazon S3 |
| Secrets | AWS Secrets Manager + External Secrets Operator |
| DNS/TLS | Route 53 + ACM |
| Observabilidade | CloudWatch, Managed Prometheus e Managed Grafana |
| State Terraform | S3 com Object Lock ou versionamento + DynamoDB locking |

## Arquitetura AWS inicial

```mermaid
flowchart TD
  DNS[Route 53] --> ACM[ACM]
  ACM --> ALB[Application Load Balancer]
  ALB --> INGRESS[AWS Load Balancer Controller]

  INGRESS --> API[RAG API]
  INGRESS --> WEB[Web opcional]

  API --> NEO[Neo4j]
  API --> RDS[(RDS PostgreSQL)]
  API --> CACHE[(ElastiCache Redis)]
  API --> OLL[Ollama GPU]

  WORK[Worker Python] --> NEO
  WORK --> RDS
  WORK --> CACHE
  WORK --> OLL
  WORK --> S3[(S3 documentos)]

  WORKLOADS[EKS IRSA] --> SM[AWS Secrets Manager]
  OBS[CloudWatch / Prometheus] --> API
  OBS --> WORK
  OBS --> NEO
```

## Segurança AWS

- nunca use credenciais estáticas em Terraform;
- use AWS SSO ou credenciais temporárias;
- use IAM Roles for Service Accounts no EKS;
- mantenha RDS, Redis, Neo4j e storage sem IP público;
- use Security Groups e Network Policies;
- habilite encryption at rest;
- criptografe o state no S3;
- habilite MFA e aprovação humana para produção;
- aplique S3 Block Public Access.

## Backend S3

O backend deve ficar fora do state de aplicação:

```hcl
terraform {
  backend "s3" {
    bucket         = "atdm-terraform-state"
    key            = "env/prod/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    use_lockfile   = true
  }
}
```

O bucket deve existir antes do `terraform init`.

## Identidade para Kubernetes

Crie roles com três responsabilidades distintas:

```text
atdm-rag-api: PostgreSQL, Neo4j, secrets e objetos específicos
atdm-ingestion: S3 de entrada, PostgreSQL e Neo4j
atdm-observability: escritas de métricas e logs
```

Evite reutilizar uma única Role de nó para todas as workloads.

## Dimensionamento inicial

| Ambiente | EKS | PostgreSQL | Neo4j | Ollama |
|---|---|---|---|---|
| dev | 1 node group pequeno | db.t4g.small ou equivalente | standalone, 20-50 GB | CPU ou GPU pequena |
| staging | 2-3 nós | db.t4g.medium | standalone ou 3 nós somente por requisito | GPU dedicada |
| prod | node groups separados | Multi-AZ conforme RTO | standalone com backup ou Enterprise HA | GPU dedicada |

Os tipos específicos são exemplos e devem ser validados por custo e benchmark.

## Próxima implementação

1. VPC, subnets, NAT e endpoints privados.
2. EKS, IRSA e node groups.
3. RDS PostgreSQL.
4. Neo4j em StatefulSet ou EC2.
5. ElastiCache Redis.
6. Ollama em node group GPU.
7. S3 e Secrets Manager.
8. Route 53, ACM e ALB.
9. Prometheus, Grafana e CloudWatch.
