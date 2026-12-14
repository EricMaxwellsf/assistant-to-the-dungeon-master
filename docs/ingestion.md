# Ingestão e reindexação

## Entrada

Fontes aceitas inicialmente:

- PDF;
- Markdown;
- DOCX;
- JSON;
- CSV;
- imagens e PDFs escaneados com OCR.

## Pipeline

```mermaid
flowchart LR
    A[Documento enviado] --> B[Job Redis]
    B --> C[Parser]
    C --> D[OCR quando necessário]
    D --> E[Normalização]
    E --> F[Chunks semânticos]
    F --> G[Metadados]
    G --> H[Vinculação de entidades]
    H --> I[Embedding Ollama]
    I --> J[Neo4j]
    I --> K[PostgreSQL]
```

## Estrutura de chunk

```json
{
  "chunk_id": "uuid",
  "document_id": "uuid",
  "source_hash": "sha256",
  "campaign_id": "optional",
  "system": "D&D",
  "edition": "5e",
  "document_type": "rule",
  "visibility": "public",
  "source_title": "Manual do Jogador",
  "chapter": "Combate",
  "page_start": 190,
  "page_end": 191,
  "embedding_model": "embeddinggemma",
  "embedding_dimension": 768,
  "embedding_version": "1",
  "chunk_strategy": "section-v1",
  "text": "Conteúdo do chunk"
}
```

## Invariantes

- o modelo usado em indexação e consulta deve ser o mesmo;
- `document_hash + chunk_index + chunk_strategy` define uma chave idempotente;
- mudança de modelo exige coleção ou geração nova;
- documentos atualizados não deixam chunks órfãos;
- falhas são visíveis e não marcam o documento como concluído;
- chunks privados nunca entram em resultados públicos.

## Reindexação segura

1. criar uma nova geração de chunks;
2. executar uma geração paralela no Neo4j;
3. medir cobertura e recuperação em uma amostra;
4. validar citações;
5. trocar o alias lógico usado pela API;
6. manter a geração anterior temporariamente;
7. remover somente depois de confirmar o sucesso.
