# Production

Este ambiente usa alta disponibilidade apenas onde o requisito operacional for
confirmado. Neo4j Enterprise pode ser necessário para cluster HA.

Requisitos mínimos:

- Kubernetes multi-AZ;
- PostgreSQL HA ou gerenciado;
- Neo4j standalone com snapshot ou cluster Enterprise;
- Redis HA;
- Ollama dedicado;
- ingress, TLS e WAF;
- observabilidade e alertas;
- backups e restore testado;
- pelo menos duas replicas da API.
