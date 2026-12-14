# Arquitetura C4

## 1. Contexto

```mermaid
C4Context
    title Assistant to the Dungeon Master - Contexto

    Person(dm, "Mestre", "Faz perguntas sobre regras, lore e campanha.")
    Person(player, "Jogador", "Consulta informações permitidas pelo mestre.")
    Person(contentEditor, "Curador de conteúdo", "Importa, corrige e remove fontes.")

    System(rag, "Assistant to the Dungeon Master", "RAG local com conhecimento vetorial e relacionamentos de RPG.")

    System_Ext(ollama, "Ollama", "Gera embeddings e respostas localmente.")
    System_Ext(k8s, "Kubernetes local", "Orquestra serviços e armazenamento persistente.")
    System_Ext(docker, "Docker Compose", "Executa os serviços no desenvolvimento.")

    Rel(dm, rag, "Faz perguntas e recebe respostas com fontes")
    Rel(player, rag, "Consulta regras e lore autorizado")
    Rel(contentEditor, rag, "Gerencia fontes e metadados")
    Rel(rag, ollama, "Gera embeddings e texto")
    Rel(rag, k8s, "Executa em produção local")
    Rel(rag, docker, "Executa localmente em desenvolvimento")
```

### Atores

- Mestre: pode consultar regras gerais e conteúdo privado da campanha.
- Jogador: recebe somente resultados compatíveis com sua autorização e nível de spoiler.
- Curador: importa PDFs, Markdown, DOCX e dados estruturados.

### Resultado esperado

O sistema responde com citações das fontes e deixa claro quando uma informação
não existe no corpus. Não deve inventar regras, erratas ou dados privados.

## 2. Containers

```mermaid
C4Container
    title Assistant to the Dungeon Master - Containers

    Person(user, "Usuário")

    System_Boundary(atdm, "Assistant to the Dungeon Master") {
        Container(web, "Cliente web", "Navegador", "Opcional na primeira versão; faz perguntas e mostra fontes.")
        Container(api, "RAG API", "Go", "Valida identidade, gera embedding da pergunta, busca contexto e produz a resposta.")
        Container(worker, "Ingestion Worker", "Python", "Extrai texto, cria chunks e gera embeddings.")
        ContainerDb(neo4j, "Neo4j", "Neo4j 2025+", "Guarda vetores, texto recuperável e grafo semântico.")
        ContainerDb(postgres, "PostgreSQL", "PostgreSQL", "Guarda documentos, jobs, metadados, histórico e auditoria.")
        ContainerDb(redis, "Redis", "Redis", "Fila de ingestão, locks e cache temporário.")
        Container(ollama, "Ollama", "Servidor HTTP", "Gera embeddings e completions.")
        ContainerQueue(bus, "Job queue", "Redis Streams", "Desacopla a API da ingestão pesada.")
    }

    Rel(user, web, "Usa")
    Rel(web, api, "HTTPS/JSON")
    Rel(api, neo4j, "Busca vetorial, filtros e traversal")
    Rel(api, postgres, "Consulta metadados e autorização")
    Rel(api, redis, "Cache e status de jobs")
    Rel(api, ollama, "Embedding da pergunta e geração")
    Rel(api, bus, "Enfileira reindexação")
    Rel(worker, bus, "Consome jobs")
    Rel(worker, postgres, "Atualiza documentos e jobs")
    Rel(worker, neo4j, "Insere chunks e relações")
    Rel(worker, ollama, "Gera embeddings dos chunks")
```

### Contratos principais

| Operação | Consumidor | Dependências principais |
|---|---|---|
| `POST /questions` | Cliente | PostgreSQL, Neo4j, Ollama |
| `POST /documents` | Curador | PostgreSQL, Redis |
| `GET /documents/{id}` | Curador | PostgreSQL |
| `GET /jobs/{id}` | Curador | PostgreSQL, Redis |
| `POST /reindex` | Operador | PostgreSQL, Redis, Neo4j |

## 3. Componentes da API Go

```mermaid
C4Component
    title RAG API - Componentes

    Container_Boundary(apiBoundary, "RAG API") {
        Component(http, "HTTP Router", "Go", "Rotas, validação, autenticação e serialização.")
        Component(question, "Question Use Case", "Go", "Orquestra embedding, recuperação e geração.")
        Component(retrieval, "Retrieval Service", "Go", "Busca vetorial, full-text e relações.")
        Component(authz, "Authorization Service", "Go", "Aplica campanha, papel e visibilidade.")
        Component(context, "Context Builder", "Go", "Deduplica, rerankeia e monta o contexto.")
        Component(citation, "Citation Builder", "Go", "Converte IDs recuperados em referências verificáveis.")
        Component(neoRepo, "Neo4j Repository", "Go", "Consulta vetores e relacionamentos.")
        Component(pgRepo, "PostgreSQL Repository", "Go", "Consulta fontes, versões e usuários.")
        Component(modelClient, "Ollama Client", "Go", "Chamadas REST para embeddings e completions.")
        Component(queue, "Job Publisher", "Go", "Publica jobs de ingestão.")
    }

    Rel(http, question, "Executa")
    Rel(question, authz, "Verifica autorização")
    Rel(question, retrieval, "Recupera candidatos")
    Rel(retrieval, neoRepo, "Busca vetorial e grafo")
    Rel(retrieval, pgRepo, "Aplica metadados")
    Rel(question, context, "Constrói contexto")
    Rel(question, modelClient, "Solicita embedding e resposta")
    Rel(context, citation, "Cria fontes")
    Rel(http, queue, "Envia documentos")
```

## 4. Componentes do worker Python

```mermaid
C4Component
    title Ingestion Worker - Componentes

    Container_Boundary(workerBoundary, "Ingestion Worker") {
        Component(job, "Job Consumer", "Python", "Consome Redis Streams e controla tentativas.")
        Component(parsing, "Document Parsers", "Python", "Extrai PDFs, Markdown, DOCX e dados estruturados.")
        Component(ocr, "OCR Pipeline", "Python", "Extrai texto de páginas e imagens escaneadas.")
        Component(cleaning, "Text Normalizer", "Python", "Remove ruído e preserva títulos, tabelas e referências.")
        Component(chunking, "Chunking Engine", "Python", "Cria chunks semânticos por seção e entidade.")
        Component(metadata, "Metadata Extractor", "Python", "Detecta sistema, edição, tipo e visibilidade.")
        Component(entity, "Entity Linker", "Python", "Descobre criaturas, lugares, regras e personagens.")
        Component(embedding, "Embedding Service", "Python", "Gera vetores com o mesmo modelo usado pela consulta.")
        Component(writer, "Graph Writer", "Python", "Escreve nós, relações e vetores com idempotência.")
        Component(postgresWriter, "Document Writer", "Python", "Atualiza estado e metadados transacionais.")
    }

    Rel(job, parsing, "Processa documento")
    Rel(parsing, ocr, "Se necessário")
    Rel(parsing, cleaning, "Normaliza texto")
    Rel(cleaning, chunking, "Produz chunks")
    Rel(chunking, metadata, "Enriquece chunks")
    Rel(metadata, entity, "Resolve entidades")
    Rel(entity, embedding, "Gera vetores")
    Rel(embedding, writer, "Persiste grafo")
    Rel(writer, postgresWriter, "Atualiza estado")
```

## 5. Por que Neo4j está no centro da busca

O Neo4j foi escolhido por dois motivos:

1. guarda **vetores para recuperação semântica**;
2. representa **relações de RPG** que dão contexto à recuperação.

Exemplo de grafo:

```text
(Chapter)-[:CONTAINS]->(Rule)
(Rule)-[:SUPERSEDES]->(Errata)
(Creature)-[:LIVES_IN]->(Region)
(Mission)-[:INVOLVES]->(Faction)
(Campaign)-[:USES_SYSTEM]->(System)
(Character)-[:BELONGS_TO]->(Campaign)
(Chunk)-[:REFERENCES]->(Source)
(Chunk)-[:MENTIONS]->(Entity)
```

As propriedades dos nós `Chunk` e `Entity` guardam embeddings. O índice vetorial
HNSW encontra candidatos semanticamente próximos. Cypher aplica filtros e traversal
para preservar contexto e relações.

### Por que não PostgreSQL com pgvector

PostgreSQL continua necessário, mas não é o principal repositório vetorial nesta
decisão. Ele é melhor para estado transacional, jobs, auditoria e metadados.

pgvector seria suficiente para busca vetorial pura, mas o Neo4j permite que uma
consulta vetorial seja combinada com relações como campanhas, facções, erratas,
dependências de regras e pertencimento de personagens.

### Por que não Qdrant

Qdrant possui uma melhor especialização em vetor puro e pode ter uma API mais
direta. Porém, ele não removeria a necessidade de outro grafo ou modelo relacional
para representar o domínio. Neo4j combina os dois casos de uso em um único banco.

O trade-off é pagar o custo operacional e modelar o grafo com disciplina. Neo4j
não deve virar um repositório geral de texto ou estado transacional.

## 6. Modelo Neo4j

```cypher
CREATE CONSTRAINT source_id IF NOT EXISTS
FOR (n:Source) REQUIRE n.id IS UNIQUE;

CREATE CONSTRAINT chunk_id IF NOT EXISTS
FOR (n:Chunk) REQUIRE n.id IS UNIQUE;

CREATE VECTOR INDEX chunk_embeddings IF NOT EXISTS
FOR (n:Chunk) ON (n.embedding)
OPTIONS {
  indexConfig: {
    `vector.dimensions`: 768,
    `vector.similarity_function`: 'cosine'
  }
};
```

A dimensão é um exemplo. Ela deve coincidir exatamente com o modelo de embedding
configurado e deve estar versionada junto com a estratégia de chunking.

### Nós principais

- `Source`: documento ou fonte original.
- `Chunk`: trecho recuperável e vetorizado.
- `Rule`: mecanismo ou regra do sistema.
- `Creature`: entidade de bestiário.
- `Region`: localização.
- `Faction`: organização.
- `Mission`: aventura ou tarefa.
- `Campaign`: campanha privada.
- `Character`: personagem ou NPC.
- `Errata`: correção ou errata.

### Regras do grafo

- chunks não devem conter a autorização definitiva;
- autorização deve ser calculada por IDs de campanha e papel;
- a resposta usa somente nós `Chunk` permitidos;
- relações são separadas de metadados operacionais;
- qualquer reindexação usa um conjunto novo e troca de alias/coleção lógica.

## 7. Modelo PostgreSQL

PostgreSQL guarda o estado que exige consistência transacional:

- cadastro de usuários e papéis;
- campanhas e membros;
- documentos e versões;
- jobs de ingestão;
- histórico de perguntas;
- fontes e citações;
- configuração do modelo de embedding;
- auditoria de conteúdo removido;
- checkpoints de reindexação.

PostgreSQL não será usado como vetor nesta arquitetura inicial.

## 8. Busca híbrida

```text
Pergunta
  -> autorização
  -> embedding da pergunta
  -> busca vetorial Neo4j
  -> busca lexical por termos exatos
  -> expansão por relacionamentos relevantes
  -> merge e reranking
  -> filtros finais de visibilidade
  -> contexto montado
  -> geração pelo Ollama
  -> resposta com citações
```

Neo4j pode resolver tanto a busca vetorial quanto a expansão por grafo em uma
consulta Cypher composta. A API pode usar um reranker local opcional quando o corpus
e o hardware estiverem adequados.

## 9. Implantação

### Docker Compose

```text
rag-api
rag-ingestion-worker
neo4j
postgres
redis
ollama
```

PVC locais persistem dados do Neo4j, PostgreSQL, Ollama e arquivos originais.

### Kubernetes

```text
Deployment: rag-api
Deployment: rag-ingestion
Deployment: ollama
StatefulSet: neo4j
StatefulSet: postgres
Deployment: redis
Service: rag-api
Service: neo4j
Service: postgres
PersistentVolumeClaim: neo4j-data
PersistentVolumeClaim: postgres-data
PersistentVolumeClaim: ollama-models
```

Começar com uma réplica de cada banco em um único nó local. Neo4j cluster, réplicas
e PostgreSQL HA entram somente quando houver disponibilidade contínua exigida.

## 10. Decisões não negociáveis

1. Python não acessa diretamente os bancos em rotas HTTP públicas.
2. Embedding da pergunta e dos chunks usa modelo e versão idênticos.
3. Modelo, dimensão e estratégia de chunking são versionados.
4. Reindexação é idempotente.
5. Nenhuma resposta ignora filtros de campanha ou spoiler.
6. Respostas são acompanhadas de citações verificáveis.
7. Neo4j não substitui PostgreSQL para estado transacional.
8. Docker Compose não representa a produção local; Kubernetes é a implantação alvo.
