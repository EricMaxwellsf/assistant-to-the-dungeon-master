# Staging

Este ambiente usa a mesma topologia da produção, com dados anonimizados e
capacidade reduzida.

Requisitos mínimos:

- duas replicas da API;
- PostgreSQL gerenciado;
- Neo4j standalone ou mini cluster;
- Redis standalone ou HA conforme teste;
- Ollama com recursos medidos;
- restore testado;
- credenciais separadas da produção.
