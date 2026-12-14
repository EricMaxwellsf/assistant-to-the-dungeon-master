# Registros de decisões arquiteturais

## ADR 001: Neo4j como banco vetorial e grafo

Status: Aceito.

Contexto:

O sistema precisa recuperar conteúdo semântico e representar relações específicas
de RPG, como campanhas, regras, criaturas, facções, personagens e erratas.

Decisão:

Usar Neo4j para vetores e relações semânticas, PostgreSQL para metadados e estado
transacional e Redis para jobs e cache.

Consequências positivas:

- busca vetorial e traversal podem ocorrer no mesmo banco;
- filtros de domínio podem aproveitar o grafo;
- relações ajudam a expandir e explicar o contexto recuperado;
- PostgreSQL mantém dados operacionais consistentes;
- Python pode ser escalado independentemente da API Go.

Consequências negativas:

- Neo4j adiciona uma camada de operação;
- modelagem inadequada pode criar um grafo excessivamente complexo;
- alta disponibilidade exige uma configuração Enterprise;
- um backup ou upgrade do grafo precisa ser validado separadamente.

Alternativas consideradas:

- `PostgreSQL + pgvector`: mais simples, mas reduz o suporte nativo a relações;
- `Qdrant + PostgreSQL`: especializado em vetor, mas exige outro modelo para o grafo;
- `SQLite-vec`: adequado para um único nó, não como banco central distribuído;
- `Milvus`: mais escala que o necessário nesta fase.

## ADR 002: Terraform como contrato de infraestrutura

Status: Aceito.

Contexto:

A solução precisa ser reproduzível em desenvolvimento e em cloud. AWS foi
selecionada como provedor padrão.

Decisão:

Usar Terraform com módulos agnósticos ao provedor e ambientes separados. AWS
implementa o contrato por padrão em `infrastructure/providers/aws/`. Azure e
GCP permanecem alternativas opcionais.

Consequências positivas:

- a arquitetura pode ser revisada antes da escolha do provedor;
- staging e produção podem compartilhar o mesmo desenho;
- o state fica separado por ambiente;
- CI pode validar format, sintaxe e plano;
- novos providers podem ser adicionados sem reorganizar a aplicação.

Consequências negativas:

- os módulos ainda não são provisionáveis;
- AWS é acoplada ao ambiente padrão até uma implementação alternativa ser criada;
- recursos gerenciados diferem em licenciamento, HA e operação.

## ADR 003: AWS como provider cloud padrão

Status: Aceito como opção cloud futura.

Contexto:

O projeto precisa de uma decisão inicial para reduzir ambiguidades em rede,
Kubernetes, banco, storage, secrets e observabilidade.

Decisão:

Usar AWS como default:

- Amazon EKS;
- Amazon RDS for PostgreSQL;
- Neo4j standalone no EKS ou EC2 dedicado;
- ElastiCache for Redis OSS;
- Ollama em EC2 ou node group EKS com GPU;
- Amazon S3;
- AWS Secrets Manager;
- Route 53 e ACM;
- CloudWatch, Prometheus e Grafana;
- S3 para state Terraform.

Consequências positivas:

- a equipe tem uma plataforma concreta para implementar;
- nomes, IAM e endpoints deixam de ser abstratos;
- o MVP local continua igual;
- os testes de infraestrutura podem seguir um único padrão;
- a implementação futura em Azure ou GCP exige isolamento por provider.

Consequências negativas:

- aumenta o acoplamento aos nomes e interfaces AWS;
- IRSA, RDS, EKS, ElastiCache e ALB têm custos próprios;
- credenciais e contas AWS são necessárias para executar plans reais;
- testes locais não devem provisionar recursos AWS automaticamente.

## ADR 004: On-premises para desenvolvimento e estudo

Status: Aceito.

Contexto:

O projeto precisa ser criado, testado e estudado antes de assumir custos e
operações de uma cloud. Os componentes principais já são executáveis com Docker
e Kubernetes local.

Decisão:

Para desenvolvimento e estudo, usar:

- Docker Compose como primeiro ambiente;
- K3s ou Kubernetes local como ambiente Kubernetes;
- PostgreSQL standalone;
- Neo4j standalone;
- Redis standalone;
- Ollama com CPU ou GPU local;
- Longhorn ou storage local;
- MinIO ou filesystem privado;
- Prometheus e Grafana locais;
- Vault, Sealed Secrets ou Kubernetes Secrets;
- Terraform com provider Kubernetes/Helm e backend local.

AWS permanece documentada como a primeira opção de implantação cloud futura.

Consequências positivas:

- reduz custos durante o desenvolvimento;
- permite aprender toda a solução sem conta cloud;
- mantém os documentos e dados fora de serviços externos;
- facilita debug de Docker, Kubernetes e pipelines;
- permite validar Neo4j, Ollama e a ingestão em hardware real;
- usa os mesmos Helm charts e interfaces da API.

Consequências negativas:

- backups, patches e alta disponibilidade são responsabilidade local;
- hardware, energia e discos devem ser administrados;
- GPU, storage e rede podem variar entre máquinas;
- o ambiente não deve ser considerado equivalente a produção AWS;
- a equipe precisará aprender operação, RBAC, PVC e restore localmente.

## ADR 005: Demonstração híbrida para portfólio

Status: Aceito.

Contexto:

O projeto precisa ser apresentável sem assumir custos recorrentes ou depender
de infraestrutura pública no estágio inicial.

Decisão:

Seguir a opção D: demonstração híbrida.

A entrega pública será composta por:

- repositório documentado;
- arquitetura C4;
- vídeo ou GIF da execução local;
- screenshots reais;
- Docker Compose reproduzível;
- Kubernetes local;
- ADRs e Terraform;
- instruções de execução.

Nenhum demo público permanente será anunciado antes de existir uma implementação
gratuita ou de baixo custo realmente validada.

AWS continua como opção futura de produção.
