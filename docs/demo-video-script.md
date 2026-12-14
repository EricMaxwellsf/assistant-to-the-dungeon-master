# Roteiro da demonstração em vídeo

## Objetivo

Gravar uma demonstração de 2 a 4 minutos mostrando o projeto funcionando
on-premises.

## Preparação

Use apenas dados públicos:

- uma ou duas fontes com licença apropriada;
- uma criatura fictícia;
- uma regra fictícia;
- uma campanha pública;
- nomes fictícios;
- corpus pequeno.

Não grave:

- senhas;
- credenciais;
- secrets;
- arquivos privados;
- nomes reais de campanhas;
- spoilers reais;
- dados pessoais.

## Roteiro

### 0:00-0:25 - Problema

Mostrar o README e dizer:

> Assistente RAG local para consultar regras, lore e campanhas de RPG com fontes
> rastreáveis.

Mostrar o objetivo em uma frase:

- não inventar regras;
- citar documentos;
- respeitar visibilidade;
- preservar o contexto do grafo.

### 0:25-0:50 - Arquitetura

Mostrar o diagrama C4 ou um diagrama simples:

```text
Usuário -> Go API -> Ollama
                    -> Neo4j
                    -> PostgreSQL
Python Worker -> Redis -> Neo4j/PostgreSQL
```

Explicar brevemente:

- Neo4j: vetor e grafo;
- PostgreSQL: metadados e jobs;
- Redis: fila;
- Python: ingestão;
- Go: API;
- Ollama: modelos locais.

### 0:50-1:25 - Ingestão

Enviar ou selecionar um documento público.

Mostrar:

- job criado;
- parsing;
- chunking;
- geração de embeddings;
- chunk criado no PostgreSQL;
- nó criado no Neo4j;
- job marcado como concluído.

Não mostrar o terminal ocultando erros ou logs fabricados.

### 1:25-2:15 - Consulta

Fazer uma pergunta real baseada no documento.

Mostrar:

- embedding da pergunta;
- busca vetorial;
- expansão por relações;
- reranking;
- resposta;
- página e seção;
- texto citado;
- indicação de incerteza.

Usar uma pergunta cuja resposta exista no corpus.

### 2:15-2:45 - Neo4j

Abrir uma consulta Cypher mostrando:

- entidades encontradas;
- relações;
- vínculo do chunk com a fonte;
- caminho usado no contexto.

Exemplo conceitual:

```cypher
MATCH (c:Chunk)-[:MENTIONS]->(e:Entity)
WHERE c.campaign_id = $campaignId
RETURN c, e
LIMIT 25;
```

### 2:45-3:15 - Operação

Mostrar Docker Compose ou Kubernetes:

- containers/pods ativos;
- Neo4j persistente;
- PostgreSQL persistente;
- Ollama ativo;
- worker ativo.

Opcional: reiniciar um container e mostrar que dados persistiram.

### 3:15-3:45 - Evidência e próximo passo

Mostrar:

- testes;
- Terraform fmt/validate;
- roadmap;
- opção AWS futura;
- restrições locais.

Encerrar com:

> Toda a aplicação funciona localmente; AWS é uma opção de evolução e não um
> requisito para rodar o projeto.

## Artefatos a gerar

- `docs/screenshots/01-compose-running.png`;
- `docs/screenshots/02-ingestion-job.png`;
- `docs/screenshots/03-neo4j-graph.png`;
- `docs/screenshots/04-question-answer.png`;
- `docs/screenshots/05-citations.png`;
- `docs/video/portfolio-demo.webm`.

Somente registrar artefatos após a aplicação estar funcional.
