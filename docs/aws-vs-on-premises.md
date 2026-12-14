# AWS versus on-premises

## Resumo

| Dimensão | AWS | On-premises |
|---|---|---|
| Objetivo inicial | Produção em cloud | Desenvolvimento e estudo |
| Kubernetes | Amazon EKS | K3s, Kind, K3d ou MicroK8s |
| PostgreSQL | Amazon RDS | StatefulSet ou VM local |
| Redis | ElastiCache | StatefulSet ou VM local |
| Neo4j | StatefulSet no EKS ou EC2 | StatefulSet local ou VM |
| Ollama | EC2 GPU ou node EKS GPU | CPU/GPU local |
| Arquivos | Amazon S3 | MinIO, NFS ou filesystem |
| Secrets | AWS Secrets Manager | Vault, Sealed Secrets ou secrets locais |
| DNS/TLS | Route 53, ACM e ALB | DNS interno e CA própria ou Let's Encrypt |
| Observabilidade | CloudWatch e serviços gerenciados | Prometheus, Loki e Grafana |
| State Terraform | S3 | backend local ou MinIO |
| Operação | responsabilidade compartilhada | equipe local |
| Custo inicial | infraestrutura sob demanda | uso de hardware existente |
| Privacidade | conta e região AWS | dados fisicamente locais |
| Alta disponibilidade | serviços gerenciados | precisa ser projetada |

## AWS

AWS é a opção cloud futura para o projeto.

Vantagens:

- EKS, RDS, ElastiCache e S3 reduzem a operação;
- backups, patches e armazenamento gerenciado;
- IAM, redes privadas e auditoria;
- elasticidade;
- infraestrutura reproduzível com Terraform;
- integração com DNS, TLS e observabilidade.

Desvantagens:

- custos recorrentes;
- mais complexidade de IAM;
- dependência de conta, região e conectividade;
- a GPU pode ser limitada ou cara;
- engenharia e custos precisam ser monitorados.

Serviços AWS previstos:

- EKS;
- RDS PostgreSQL;
- Neo4j em StatefulSet ou EC2;
- ElastiCache Redis;
- Ollama em EC2 ou node group GPU;
- S3;
- Secrets Manager;
- Route 53;
- ACM;
- CloudWatch.

## On-premises

On-premises é a opção escolhida para desenvolvimento e estudo.

Vantagens:

- custo inicial baixo quando há hardware disponível;
- dados permanecem no ambiente local;
- possibilita trabalhar sem internet;
- controle total sobre GPU, storage e rede;
- feedback rápido para Docker, Kubernetes e RAG;
- infraestrutura simples para aprender.

Desvantagens:

- backup e restore são responsabilidade própria;
- há risco de falha de energia e disco;
- patches e segurança não são gerenciados;
- HA exige pelo menos mais hardware;
- backup externo é obrigatório;
- expansão física é mais lenta.

Serviços locais previstos:

- Docker Compose;
- K3s ou Kubernetes local;
- PostgreSQL;
- Neo4j;
- Redis;
- Ollama;
- Longhorn ou storage local;
- MinIO;
- Nginx ingress;
- Prometheus, Loki e Grafana.

## Compatibilidade da aplicação

A escolha não altera:

- API Go;
- worker Python;
- Neo4j como banco vetorial e grafo;
- PostgreSQL para metadados;
- Redis para fila;
- Ollama para embeddings e geração;
- Helm charts;
- contratos HTTP;
- testes RAG;
- variáveis de ambiente.

Somente os módulos Terraform e os serviços de plataforma mudam.

## Decisão do projeto

Para fins de desenvolvimento e estudo, o projeto seguirá o modo on-premises.

AWS será mantida como alternativa cloud documentada e implementada depois que:

1. Docker Compose estiver estável;
2. K3s ou Kubernetes local estiver estável;
3. Neo4j e PostgreSQL tiverem backup testado;
4. Ollama tiver benchmark local;
5. ingestão e consulta tiverem testes;
6. os Helm charts estiverem reutilizáveis.
