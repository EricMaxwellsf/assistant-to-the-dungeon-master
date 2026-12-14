# Apresentação híbrida para portfólio

## Status

O projeto segue a opção D: demonstração híbrida.

A arquitetura completa é executada on-premises. Uma versão web gratuita não é
prometida neste estágio. O portfólio apresenta o sistema completo por meio de
documentação, capturas, GIFs ou vídeo e instruções reproduzíveis.

## Visão geral

```mermaid
flowchart LR
  DEMO[Demonstracao curta gravada] --> SOURCE[Repositorio publico]
  VIDEO[Video da arquitetura local] --> SOURCE
  README[README de portfólio] --> SOURCE

  SOURCE --> COMPOSE[Docker Compose]
  COMPOSE --> API[API Go]
  COMPOSE --> WORKER[Worker Python]
  COMPOSE --> NEO[(Neo4j)]
  COMPOSE --> PG[(PostgreSQL)]
  COMPOSE --> REDIS[(Redis)]
  COMPOSE --> OLL[Ollama]

  COMPOSE --> K8S[K3s/Kubernetes local]
  K8S --> EVIDENCE[Logs, grafo e metricas]
```

## Apresentação em duas camadas

### 1. Visão pública

Um recrutador ou avaliador pode entender o projeto em menos de dois minutos:

1. problema;
2. arquitetura C4;
3. escolha do Neo4j;
4. pipeline de ingestão;
5. API Go;
6. worker Python;
7. Ollama;
8. Docker Compose;
9. Kubernetes local;
10. vídeo ou GIF da execução.

Os recursos visíveis no repositório são:

- README executivo;
- diagramas Mermaid;
- ADRs;
- arquitetura C4;
- modelo Neo4j;
- scripts e imagens de demonstração;
- vídeo ou GIF;
- comandos de execução.

### 2. Evidência técnica

A demonstração completa deve mostrar:

- ingestão de um documento público;
- criação de chunks;
- embeddings gerados pelo Ollama;
- nós e relações criados no Neo4j;
- metadados persistidos no PostgreSQL;
- job processado pelo Redis;
- resposta da API Go;
- fontes e citações;
- containers reiniciados sem perda de dados;
- métricas básicas.

## O que não será anunciado

Não apresentar como disponível publicamente:

- Ollama hospedado grátis;
- GPU gratuita permanente;
- Neo4j Aura público;
- API Render gratuita 24 horas;
- alta disponibilidade;
- Kubernetes cloud;
- ingestão sem limite;
- dados privados ou spoilers.

AWS pode ser apresentada como opção futura, não como implementação ativa.

## Estrutura da demonstração

```text
docs/
  portfolio-presentation.md
  demo-video-script.md
  screenshots/
    01-compose-running.png
    02-ingestion-job.png
    03-neo4j-graph.png
    04-question-answer.png
    05-citations.png
  video/
    portfolio-demo.webm
```

Os diretórios `screenshots/` e `video/` devem ser criados somente após existirem
artefatos reais. Não use imagens de mock sem indicar que são ilustrativas.

## Mensagem para recrutadores

> O projeto demonstra um RAG local para RPG, combinando Neo4j para busca vetorial
> e grafo semântico, PostgreSQL para metadados, Redis para ingestão assíncrona,
> Python para processamento de documentos, Go para a API e Ollama para embeddings
> e geração. A execução principal é on-premises, com Docker Compose e Kubernetes
> local, permitindo controle, privacidade e estudo operacional.

## Roteiro público

1. Abrir o README.
2. Explicar o problema.
3. Mostrar a arquitetura C4.
4. Explicar por que Neo4j possui vetor e grafo.
5. Mostrar o pipeline de ingestão.
6. Executar uma pergunta.
7. Mostrar a resposta e citações.
8. Mostrar o grafo Neo4j.
9. Mostrar containers ou pods.
10. Explicar a opção AWS futura.

## Critérios de conclusão

A apresentação híbrida está pronta quando:

- o README possui menos de 2 minutos de leitura para o resumo;
- o vídeo possui 2-4 minutos;
- os resultados são reproduzíveis;
- o corpus demonstrado é público;
- nenhum segredo aparece na tela;
- nenhum documento privado aparece;
- as fontes são verificáveis;
- a arquitetura real corresponde ao vídeo;
- o Docker Compose inicia com um comando documentado;
- o demo não exige AWS.
