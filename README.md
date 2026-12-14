# Assistant to the Dungeon Master

Assistente RAG local para consultas sobre RPG, regras, campanhas, livros,
personagens, criaturas e lore.

## Stack inicial

- Python: ingestão, parsing, OCR, chunking e jobs de reindexação
- Go: API HTTP, consulta RAG e orquestração
- Neo4j: banco vetorial, grafo semântico e busca híbrida de RPG
- PostgreSQL: metadados, transações, histórico e rastreabilidade
- Redis: fila de jobs e cache
- Ollama: embeddings locais e geração de respostas
- Docker Compose: ambiente de desenvolvimento
- Kubernetes: implantação local e persistência
- AWS: opção cloud documentada
- On-premises: proposta padrão para desenvolvimento e estudo
- Terraform: provisionamento dos ambientes cloud
- Kubernetes local: ambiente principal de desenvolvimento

## Objetivo

Responder perguntas técnicas e narrativas usando fontes rastreáveis, respeitando
campanha, sistema, edição, visibilidade de spoilers e contexto do usuário.

## Documentação

- [Arquitetura C4](docs/c4-architecture.md)
- [Ingestão e reindexação](docs/ingestion.md)
- [Apresentação híbrida para portfólio](docs/portfolio-presentation.md)
- [Roteiro de demonstração](docs/demo-video-script.md)
- [Infraestrutura em Terraform](docs/cloud-infrastructure.md)
- [AWS versus on-premises](docs/aws-vs-on-premises.md)
- [Execução on-premises](docs/on-premises.md)
- [Estrutura Terraform](infrastructure/README.md)
- [Decisões arquiteturais](docs/adr/README.md)

## Início rápido

A implementação ainda não está criada. Este repositório começa com a especificação
arquitetural e a modelagem dos componentes.
