# Registros de decisões arquiteturais

## ADR 001: Neo4j como banco vetorial e grafo

Status: Proposto.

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

Status: Proposto.

Contexto:

A solução precisa ser reproduzível em desenvolvimento e em uma cloud, mas AWS,
Azure e GCP ainda não foram escolhidos.

Decisão:

Usar Terraform com módulos agnósticos ao provedor e ambientes separados. Os
módulos começam como contratos de interface. Cada cloud implementa o contrato
depois em `infrastructure/providers/<cloud>`.

Consequências positivas:

- a arquitetura pode ser revisada antes da escolha do provedor;
- staging e produção podem compartilhar o mesmo desenho;
- o state fica separado por ambiente;
- CI pode validar format, sintaxe e plano;
- novos providers podem ser adicionados sem reorganizar a aplicação.

Consequências negativas:

- os módulos ainda não são provisionáveis;
- um provider específico adiciona uma etapa de implementação;
- recursos gerenciados diferem em licenciamento, HA e operação.
