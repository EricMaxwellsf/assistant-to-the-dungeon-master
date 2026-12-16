# Token ingestion for the RPG RAG

**Approved**: 2026-12-16 - user: "sim" (to: "Você aprova o plano de ingestão de documentos na versão que já contém as respostas?")
**Settled mid-build:** none
**Review:** pending
**Fix pass:** pending
**Break the plan:** round 1 - critical: 2 - C1 a document deleted during its first ingestion or a reindex came back → `Source` created at registration, PostgreSQL tombstone under a row lock checked by every switch, purge only after the lease ends (criteria 6, 25, 37–39); C2 campaign documents had no removal path after the campaign was deleted → service route `DELETE /campaigns/{id}/documents` (40). High: H1 chunk ids undefined, reindex would overwrite live chunks → ids and idempotency key include the generation (20, 27); H2 `prompt_eval_count` is per request → local count enforced before the call, single-input comparison in Q8 (22, Q8); H3 foundations owned by later plans, no stop/restart story → S0 owns verifier, storage and lease, parse in a bounded child process, title limit (1–3, 10, 19); H4 all-or-nothing reindex blocked by one source, overwritable uploads, audio sources unaccounted → `force` with listed failures, immutable copy after verification, audio rebuilt from transcripts (11, 33, 34, Q10); H5 switch across two databases → active pointer only in Neo4j (35); H6 DOCX and Markdown have no pages → heading-path label, a change to the approved QA plan (14, Q9); H7 operator had no token → separate operator issuer and key (1, 8, Q11); H8 quota unenforced → quota, pending-upload cap, sweeper (5, 12); H9 reindex tied to EmbeddingGemma → registered model profiles (32); H10 retry answers contradicted → precedence defined (7); H11 model digest never checked → digest check before each job and query (23, Q9)

## Problem

Rules, lore and campaign documents exist only as files. The assistant cannot answer
from them because nothing turns a document into retrievable, versioned, authorized and
cited chunks: `services/rag-ingestion/main.py` answers only `/healthz` and
`/api/v1/status`. The two approved plans built on top of this one —
[question answering](../question-answering/plan.md) and
[audio session ingestion](../audio-session-ingestion/plan.md) — cannot start until it
exists. Done carelessly, ingestion would produce chunks too large for the embedding
model, split tables and rule sections, mix incompatible embedding models, duplicate
chunks on retry, let a GM's document reach another campaign, or leave chunks behind after
a deletion. The source gives no measured evidence beyond this.

When this ships, the operator can add rulebooks to the shared corpus and a GM can add
house rules and lore to their own campaign; each document becomes deterministic,
located chunks (page for PDF, heading path for DOCX and Markdown) under one embedding
generation, which questions can use, and which a retry, a reindex or a deletion never
leaves half-done.

## Must never

| Must never | Mechanism | Criterion |
| --- | --- | --- |
| a GM's document reaches another campaign or the shared corpus | `campaign_id` taken from the token; corpus writes only with an `OPERATOR` token from the operator issuer, which RPG de Quinta cannot sign; campaign visibility limited to `campaign` and `dm_only` | 1, 8, 9 |
| a file uploaded for one campaign is registered by another, a client holds bucket credentials, or a stored file is replaced after verification | single-use `upload_id` bound to scope and uploader; presigned PUT with signed `Content-Length`; verified file copied to an immutable key the URL cannot reach | 4, 7, 11 |
| a chunk is silently truncated by the embedding model | every chunk ≤ 800 tokens by the profile's tokenizer, prefix included, checked before the call; tables split by rows; `truncate: false` | 15, 16, 22 |
| a failed ingestion or reindex damages what questions use today | chunk ids and job keys scoped to the generation; the active pointer moves only after the new chunks are complete | 20, 25, 26, 35 |
| chunks of two models, prompt formats or model weights are compared with each other | immutable generation identity from a registered profile; live digest checked before each job; one Neo4j transaction flips every source and the active generation | 23, 24, 32, 35 |
| a retry duplicates chunks or embeddings | idempotency key `(document_id, embedding_generation_id)`; deterministic chunk ids; embeddings reused | 20, 27 |
| a deleted document keeps answering, comes back, or stays in stored answers — including after its campaign is deleted | tombstone under a row lock before the route returns; every switch checks it; purge after the lease ends; campaign purge route for RPG de Quinta | 6, 25, 37, 38, 39, 40 |
| one GM fills the storage or one file kills the only worker | per-campaign quota and pending-upload cap with a sweeper; parsing in a child process with memory and time limits; at most 3 attempts | 5, 12, 19, 3 |
| ingestion starves the GPU and the question queue | one ingestion worker; at most 32 chunks per embed call | 22 |

## External behavior

| Behavior relied on | Verified by | Evidence |
| --- | --- | --- |
| Ollama offers no tokenize endpoint, so token counts come from a local copy of the model's tokenizer | doc | https://docs.ollama.com/api and https://docs.ollama.com/llms.txt list generate, chat, embed and model management, no tokenize; read 2026-12-15 |
| Ollama `POST /api/embed` takes `input` as a string or an array, returns `embeddings` and one `prompt_eval_count` for the whole request, and truncates over-long input unless `truncate: false`, in which case it returns an error | doc | https://docs.ollama.com/api/embed — "If true, truncate inputs that exceed the context window. If false, returns an error."; read 2026-12-15 |
| EmbeddingGemma: 768 dimensions (512/256/128 by MRL), 2 048-token context, recommended prefixes — a title-and-text prefix for documents and a search-result task prefix for queries (exact strings in door 6) —, needs Ollama ≥ 0.11.10 (the cluster runs 0.13.5) | doc | https://huggingface.co/google/embeddinggemma-300m — "Maximum input context length of 2048 tokens"; https://ollama.com/library/embeddinggemma; read 2026-12-15 |
| EmbeddingGemma's files on Hugging Face are gated by Google's Gemma terms (license `gemma`, not OSI) — downloading its tokenizer needs the HF account and token the user agreed to create | doc | https://huggingface.co/google/embeddinggemma-300m — "you have to accept the conditions to access its files and content"; read 2026-12-15 |
| Docling (MIT) parses PDF and DOCX with layout, reading order and table structure; heading levels are opt-in; models come from `docling-tools models download` and `--artifacts-path`; plain Markdown input is not listed; its DOCX backend has no pages (`supports_pagination() -> False`) | doc | https://github.com/docling-project/docling; https://docling-project.github.io/docling/reference/cli/; https://raw.githubusercontent.com/docling-project/docling/main/docling/backend/msword_backend.py (read by the break round 2026-12-15) |
| Docling keeps page numbers, heading paths, two-column order, sidebars and stat-block tables of real RPG PDFs, runs offline from pre-fetched artifacts, and stays within 4 GiB on a 300-page book | assumed | `blocks` Q8 spike on the SRD 5.1 PDF (CC-BY-4.0), before S2 |
| the local tokenizer counts exactly what Ollama counts for the same text, and `GET /api/tags` reports the digest of the loaded model | assumed | `blocks` Q8 spike: 50 chunks embedded one per call, local count against `prompt_eval_count`; digest read before and after a re-pull |
| PyMuPDF is AGPL v3, so it is not used | doc | https://github.com/pymupdf/PyMuPDF — "Open source — GNU AGPL v3"; read 2026-12-15 |
| SeaweedFS enforces presigned PUT key, expiry and signed `Content-Length` | sandbox | 2026-12-15, [audio spike Q10 results](../audio-session-ingestion/spikes/q10/results.md), checks C2–C4 and C11 |

## Shape

This plan is built first, so it owns the pieces the approved plans reuse: the
delegation-token verifier (question-answering door 3), the object-storage port and the
SeaweedFS deployment (audio door 10 and criterion 52's SeaweedFS half), and the job lease
with reaper and attempt cap (audio door 2, generalized). The rules that decide what is
stored and seen — token issuers and roles, upload ownership and quota, visibility and
corpus rules, token counting and chunk boundaries, generation identity and switching,
idempotency, deletion — run in the application layers of `rag-api` (Go) and
`rag-ingestion` (Python) behind ports (`TokenVerifier`, `ObjectStoragePort`,
`ParserPort`, `TokenizerPort`, `EmbeddingPort`, `ChunkStore`, `JobStore`), where unit
tests reach them without Docling, Ollama or Neo4j.

1. RPG de Quinta backend (for a GM) or the operator CLI calls POST /api/v1/documents/uploads (door 1) -> `rag-api` (exists) -> `TokenVerifier` (door 10) checks issuer and role; the quota is checked; a single-use `upload_id` and a presigned PUT come back through `ObjectStoragePort` (new)
2. the caller registers with POST /api/v1/documents (door 1) -> `rag-api` (exists) applies retry precedence, ownership, visibility and corpus rules (door 9), stats the object, persists `Document` and `IngestionJob` (`queued`), creates the Neo4j `Source` with `state: pending`, publishes `document.ingest`
3. `rag-ingestion` (exists) takes the job lease (door 8), downloads the upload, verifies `source_sha256`, copies it to the immutable key and deletes the upload key
4. `ParserPort` (door 2) -> `DoclingParser` (new) for PDF and DOCX, `MarkdownParser` (new) for Markdown, in a child process with memory and time limits, emit ordered blocks with heading path, page (PDF only) and kind
5. `TextNormalizer` (new) removes extraction noise, keeps block boundaries
6. `SemanticChunker` (door 3) counts tokens through `TokenizerPort` (door 4), prefix included, and emits 400–600-token chunks (800 maximum, 80 overlap), splitting long tables by rows with the header repeated
7. `ChunkMetadataBuilder` (new) attaches document, campaign, `system_code`, visibility, location (page range or heading path), chunk index and generation
8. `EntityLinker` (door 5) links allowlisted entities and records `source_chunk_ids`
9. `EmbeddingGenerator` (door 6) checks the live model digest, embeds at most 32 chunks per call with the profile's document prefix and `truncate: false`, and checks the dimension
10. `Neo4jWriter` (door 7) writes chunks under the generation; `PostgresWriter` (door 8) locks the document row, refuses if `deleting`, and only then the Neo4j switch of `Source.active_generation_id` runs and the row commits
11. out: `IngestionJob` `completed`; question answering reads the active generation

```mermaid
flowchart LR
    C["RPG de Quinta backend / operator CLI"] -->|1. upload request| API["rag-api (exists) → TokenVerifier (door 10)"]
    API -->|1. presigned PUT| OS["ObjectStoragePort (new)"]
    C -->|2. register| API
    API -->|2. document.ingest| Q["Redis Streams (exists)"]
    Q -->|3. lease, sha256, immutable copy| ING["rag-ingestion (exists)"]
    ING -->|4. blocks in child process| P["ParserPort (door 2) → DoclingParser (new) / MarkdownParser (new)"]
    ING -->|5. normalize| N["TextNormalizer (new)"]
    ING -->|6. chunks| SC["SemanticChunker (door 3) → TokenizerPort (door 4)"]
    ING -->|7. metadata| MB["ChunkMetadataBuilder (new)"]
    ING -->|8. entities + provenance| EL["EntityLinker (door 5)"]
    ING -->|9. digest check, ≤ 32 per call| EG["EmbeddingGenerator (door 6)"]
    EG -->|10. write generation| NW["Neo4jWriter (door 7)"]
    NW -->|10. lock, tombstone check, switch| PW["PostgresWriter (door 8)"]
```

**Changes underneath**

| Front | What changes |
| --- | --- |
| domain | new terms `Document`, `Source`, `Chunk`, `EmbeddingGeneration`, `ModelProfile`, `IngestionJob`, location (`PageRangeLocation` or `HeadingLocation`); visibility vocabulary (door 9); roles `GM`, `PLAYER`, `SERVICE` from RPG de Quinta and `OPERATOR` from the operator issuer |
| stored data | PostgreSQL: `documents` (with `state`), `uploads` (shared with audio), `ingestion_jobs` (lease, epoch, attempts), `embedding_generations` (record and history), `document_audit`; Neo4j: `Source` (`state`, `active_generation_id`), `Chunk`, `Entity` with provenance, singleton `:ActiveGeneration` (the serving pointer); range indexes on `Chunk.campaign_id`, `system_code`, `generation_id`; no vector index; object keys `uploads/<scope>/<upload_id>` and `documents/<scope>/<document_id>`; nothing to backfill |
| readers | question answering reads chunks, `Source.state`, the active generation and its digest; the audio plan reuses verifier, storage, lease, chunker, writers and generation switch, and provides the rebuild of a session source from its stored transcript for reindex (criterion 33) |
| shared code | approved question-answering plan — agreed in Q9 and written there: question embedding with the profile's query prefix; query model and digest read from Neo4j `:ActiveGeneration` and checked against the live digest; a citation label for chunks without pages; door 3 accepts the operator issuer; its criterion 2 is delivered here (criterion 1) |
| shared code | approved audio plan — agreed in Q9 and written there: its SeaweedFS deployment, the SeaweedFS half of criterion 52 and its lease (criteria 12–16) are delivered here as S0 and reused; audio sessions join the reindex through criterion 33 |
| shared code | `docs/ingestion.md` (chunk JSON, idempotent key, invariants) and `docs/c4-architecture.md` §6 (vector index) updated with this plan |
| infrastructure | `rag-ingestion` image moves from `python:3.12-alpine` to a glibc base with Docling, its pre-fetched artifacts and the EmbeddingGemma tokenizer (pinned by hash); pod memory limit 4 GiB; SeaweedFS with a PVC; an operator Ed25519 key kept outside the repository; `ollama` pulls `embeddinggemma` |

```mermaid
erDiagram
    Campaign ||--o{ Document : "owns (campaign documents)"
    Upload ||--o| Document : "used by"
    Document ||--|| Source : "is"
    Source ||--o{ Chunk : "contains"
    Chunk }o--|| EmbeddingGeneration : "belongs to"
    EmbeddingGeneration }o--|| ModelProfile : "built with"
    Chunk }o--o{ Entity : "mentions (provenance)"
    Document ||--o{ IngestionJob : "processed by"
    Document ||--o{ DocumentAudit : "audited by"
```

New: all of the above. One-way constraints: `upload_id` used once; `(scope, source_sha256)`
unique; one active generation per source; one `:ActiveGeneration`; a generation's
identity never changes; chunk id `hash(source_id, generation_id, chunk_index)` (doors 6, 7).

```mermaid
stateDiagram-v2
    [*] --> queued : POST documents (Source pending)
    queued --> running : lease taken
    queued --> queued : reindex in progress (waits)
    running --> running : lease expired, reaper republishes (attempt counted)
    running --> completed : chunks written, generation switched, Source active
    running --> failed : parse_failed / no_text / file_too_complex / source_checksum_mismatch / token_overflow / model_digest_mismatch / attempts exhausted
    queued --> cancelled : document deleting
    running --> cancelled : document deleting
    completed --> [*]
    failed --> [*]
    cancelled --> [*]
```

## Surface

| Route | In | Out | Status | Who |
| --- | --- | --- | --- | --- |
| `POST /api/v1/documents/uploads` | optional `campaign_id`, `size_bytes`, `format` (`pdf`, `docx`, `md`) | `upload_id`, `upload_url`, `expires_at` | `201`, `401`, `403`, `413` `file_too_large` / `campaign_quota_exceeded`, `422` `unsupported_format`, `429` `too_many_pending_uploads` | `GM` of the campaign for campaign documents; `OPERATOR` for corpus documents; others `403` |
| `POST /api/v1/documents` | `upload_id`, `source_sha256`, `title` (1–200 chars), `visibility`, `system_code` (corpus only), optional `edition`, `language` (`pt`, `en`) | `document_id`, `job_id` | `202` new, `200` same request repeated, `400`, `401`, `403`, `409` `document_exists`, `422` `upload_not_owned` / `invalid_visibility` / `source_not_found` | same as above |
| `GET /api/v1/jobs/{job_id}` | job id | `status`, `stage`, attempts, counters, error | `200`, `401`, `404` | creator of the job, `GM` of its campaign, or `OPERATOR`; others `404` |
| `DELETE /api/v1/documents/{document_id}` | document id | deletion `job_id` | `202`, `401`, `404` | `GM` of the document's campaign; `OPERATOR` for corpus documents; others `404` |
| `DELETE /api/v1/campaigns/{campaign_id}/documents` | campaign id | deletion `job_id` | `202`, `401`, `403` | RPG de Quinta backend with a `SERVICE` token for that campaign; others `403` |
| `POST /api/v1/reindex` | target `model_profile`, optional `force` | reindex `job_id` | `202`, `401`, `403`, `409` `reindex_in_progress`, `422` `unknown_profile` | `OPERATOR` only; others `403` |

## Landing

| One-way door | Literal shape | Alternative rejected |
| --- | --- | --- |
| 1. document upload and registration | single-use `upload_id` bound to scope (campaign or corpus) and uploader; presigned PUT to `uploads/<scope>/<upload_id>` with signed `Content-Length` ≤ 100 MB; after verification the worker copies to `documents/<scope>/<document_id>` and deletes the upload key; `(scope, source_sha256)` unique | a free key from the caller — bypasses authorization; reading the upload key forever — a reused presigned URL could replace the file |
| 2. parser dependency | `ParserPort`; `DoclingParser` (MIT) for PDF and DOCX, heading hierarchy on, models from a pre-fetched artifacts path, no network at run time, in a child process; `MarkdownParser` for `.md` | PyMuPDF — AGPL v3; plain text extraction — loses tables, headings and reading order |
| 3. chunk policy | 400–600 target tokens, 800 maximum, 80 overlap, boundaries at headings, then paragraphs, then sentences; a table over 800 tokens split into row groups that each repeat the header row; each chunk keeps its heading path | fixed character slices — ignore tokens and split tables; keeping oversized tables whole — over 2 048 tokens the model cannot embed them |
| 4. token counting | `TokenizerPort` backed by the active model profile's tokenizer file, pinned by SHA-256 and recorded in the generation; counts include the profile's document prefix | a generic tokenizer — counts differ from the model's; reading `prompt_eval_count` — one total per call, not per chunk |
| 5. entity scope | allowlist `rule`, `creature`, `region`, `faction`, `mission`, `campaign`, `character`; every entity and relation carries `source_chunk_ids` | model-invented types — unstable vocabulary; entities without provenance — leak `dm_only` content through the graph |
| 6. model profiles and generation identity | `ModelProfile{name: "embeddinggemma-v1", ollama_model, dimension: 768, context: 2048, tokenizer_sha256, document_prefix: "title: {title} \| text: {text}", query_prefix: "task: search result \| query: {query}"}` registered in code; generation `{profile, model_digest, chunk_strategy: "section-v1"}` immutable | vectors without model and prompt identity — untestable after a change; a reindex taking free model names — wrong tokenizer and prefixes for any other model |
| 7. Neo4j generation write and switch | chunk ids `hash(source_id, generation_id, chunk_index)`; `Source.active_generation_id` and `state` changed only after the PostgreSQL tombstone check; a reindex flips every `Source` and the singleton `:ActiveGeneration` in one Neo4j transaction; PostgreSQL keeps a record updated after the flip and reconciled from Neo4j at start-up | ids without the generation — a reindex overwrites live chunks; the active pointer in PostgreSQL — a switch across two databases can half-commit |
| 8. job lease and state machine | `queued`, `running`, `completed`, `failed`, `cancelled`, terminal states never leave; PostgreSQL lease 5 min renewed every 60 s with an epoch, writes conditional on the epoch, reaper every 5 min, at most 3 attempts per stage including process kills — the same mechanism the audio plan uses | boolean flags — lose retry history; Redis idle time as liveness — two sources of truth |
| 9. visibility and corpus rule | campaign documents: `campaign_id` from the token, `visibility ∈ {campaign, dm_only}`; corpus documents: no `campaign_id`, `OPERATOR` only, `visibility ∈ {public, gm_only}`, `system_code` required from the shared vocabulary | `public` inside a campaign — read as "for everyone"; any `SERVICE` caller writing corpus — RPG de Quinta could put a GM's file in every campaign |
| 10. token issuers | issuer `rpg-de-quinta` (Ed25519 key of RPG de Quinta: `GM`, `PLAYER`, `SERVICE`) and issuer `atdm-operator` (separate Ed25519 key held by the operator CLI: `OPERATOR` only); `aud: atdm-rag-api`, lifetime ≤ 60 s | one issuer — the operator would need RPG de Quinta's private key, which mints any GM |

- Nothing else in this change is hard to reverse

## Criteria

### S0: Foundations the other plans reuse (P1)

Token checks, object storage and job leases exist before any document is accepted.

**Acceptance Criteria**

1. WHEN a request carries a token from `rpg-de-quinta` or `atdm-operator`, signed by that issuer's key, with `aud: atdm-rag-api`, unexpired and `exp` − `iat` ≤ 60 s THEN the system SHALL take user, campaign and role only from its claims; IF any check fails, or an `OPERATOR` role comes from `rpg-de-quinta` THEN `401`.
   - RPG de Quinta key signing `OPERATOR` → 401; operator key signing `GM` → 401; lifetime 300 s → 401
2. WHEN S0 is deployed THEN SeaweedFS SHALL run with a persistent volume, the two document key prefixes and the audio buckets, and the object-storage contract suite (checks C1–C11 of the Q10 spike) SHALL pass against it.
3. WHILE a job runs the worker SHALL renew its lease every 60 s; IF the lease expires THEN the reaper SHALL republish the job and count an attempt, and IF a stage reaches 3 attempts, process kills included, THEN the job SHALL end `failed` `attempts_exhausted`.

**Independent test:** sign tokens with each key and role; run the contract suite in CI against SeaweedFS; kill a fake worker three times and confirm `failed`.

### S1: Upload and register a document (P1)

A GM adds a document to their campaign, or the operator to the corpus, and gets a job.

**Acceptance Criteria**

4. WHEN a `GM` (or `OPERATOR` for the corpus) requests an upload THEN the system SHALL record a single-use `upload_id` bound to the scope and caller and return a presigned PUT, valid 60 min, with `Content-Length` signed to `size_bytes`.
   - 100 MB → 201; 100 MB + 1 byte → 413 `file_too_large`; `format: epub` → 422
5. IF a campaign's registered bytes plus its pending uploads plus `size_bytes` exceed 1 GB THEN the system SHALL return `413` `campaign_quota_exceeded`; IF the caller already has 5 pending uploads THEN `429` `too_many_pending_uploads`.
6. WHEN a valid document is registered THEN the system SHALL persist `Document` and `IngestionJob` (`queued`), create the Neo4j `Source` with `state: pending`, publish one `document.ingest`, and return `202`.
7. WHEN a registration arrives THEN the system SHALL decide in this order: same `upload_id`, `source_sha256` and caller as an existing document → `200` with its ids; `upload_id` already used by another document or issued to another caller or scope → `422` `upload_not_owned`; another upload with the same `source_sha256` in the scope → `409` `document_exists` with the existing id.
   - RPG de Quinta times out and re-posts the same body → 200, same ids, no new job
8. IF a `PLAYER`, a `GM` of another campaign, or any `rpg-de-quinta` token without `campaign_id` requests an upload or registers THEN the system SHALL return `403` and write nothing.
9. IF the visibility does not fit the scope THEN the system SHALL return `422` `invalid_visibility`.
   - campaign `public` → 422; campaign `dm_only` → 202; corpus `gm_only` → 202; corpus `campaign` → 422
10. IF `title` is empty or longer than 200 characters THEN the system SHALL return `400`.
11. WHEN the worker has verified `source_sha256` THEN it SHALL copy the file to `documents/<scope>/<document_id>`, delete the upload key, and every later read SHALL use the copy.
    - the presigned URL is reused after verification → a new object at the upload key, the document unaffected, the object removed by the sweeper
12. WHEN the hourly sweeper runs THEN it SHALL delete upload objects never registered after 24 h and objects of refused registrations, and nothing else.

**Independent test:** as GM of A, upload and register twice; repeat after a simulated timeout; as PLAYER of A and GM of B try the same; fill A to 1 GB; reuse a presigned URL after verification.

### S2: Parse and chunk deterministically (P1)

Every document becomes ordered, bounded, located chunks.

**Acceptance Criteria**

13. IF the downloaded file's SHA-256 differs from `source_sha256` THEN the job SHALL end `failed` `source_checksum_mismatch`.
14. WHEN a PDF is parsed THEN each block SHALL keep its page number, heading path and source order; WHEN a DOCX or Markdown file is parsed THEN each block SHALL keep its heading path and order and SHALL carry no page.
15. WHEN chunks are built THEN each SHALL have 400–600 tokens except the last of a section, never more than 800 counted with the profile's tokenizer including the document prefix, and 80 tokens of overlap with the previous chunk of the same section.
16. WHEN a table exceeds 800 tokens THEN the system SHALL split it into row groups of at most 800 tokens, each starting with the header row, and SHALL never cut a row.
    - a 2 500-token equipment table → 4 chunks, each beginning with the header
17. IF a row or paragraph exceeds 800 tokens THEN the system SHALL split it at sentence boundaries; IF one sentence exceeds 800 tokens THEN at 800-token boundaries, flagged `forced_split`.
18. IF parsing yields no extractable text, or the file is encrypted or corrupt THEN the job SHALL end `failed` with `no_text` or `parse_failed` and create no chunks.
19. WHEN a file is parsed THEN the parser SHALL run in a child process limited to 4 GiB and 10 min per 100 pages; IF a DOCX expands beyond 500 MB or a PDF has more than 2 000 pages THEN the job SHALL end `failed` `file_too_complex` without parsing.
20. WHEN the same file is ingested twice under the same generation THEN chunk ids `hash(source_id, generation_id, chunk_index)`, order, token counts and locations SHALL be identical, and under a different generation the ids SHALL differ.

**Independent test:** the SRD 5.1 fixture twice; a Portuguese Markdown fixture with a long table; a DOCX; an empty, an encrypted and a zip-bomb file.

### S3: Embed and write a generation (P1)

Chunks reach Neo4j under one generation, and questions see them only when complete.

**Acceptance Criteria**

21. WHEN chunks are embedded THEN each input SHALL use the profile's document prefix, and every vector SHALL have the profile's dimension, or the job SHALL fail `dimension_mismatch`.
22. WHEN calling Ollama THEN the system SHALL send at most 32 inputs per call with `truncate: false`, only inputs whose local count is ≤ 800; IF Ollama still refuses an input for its context THEN the job SHALL fail `token_overflow`.
23. WHEN a job starts embedding THEN the system SHALL compare the loaded model's digest with the generation's `model_digest`, and IF they differ THEN fail `model_digest_mismatch` without embedding.
24. WHEN a generation is created THEN its identity SHALL be stored and never change; every chunk SHALL carry its `generation_id` and model.
25. WHEN all chunks are written THEN the system SHALL lock the document row, and IF its state is `deleting` THEN switch nothing and end the job `cancelled`; otherwise set `Source.active_generation_id` and `state: active` in Neo4j, then commit the row and mark the job `completed`.
26. IF any write fails THEN the source's previous active generation SHALL stay active and unchanged.
27. WHEN a job keyed `(document_id, embedding_generation_id)` is retried after embedding succeeded but the write failed THEN the system SHALL reuse the stored embeddings and create no duplicate chunk ids.
28. IF an embed call fails THEN the system SHALL retry it at most 3 times and then end the job `failed`.

**Independent test:** inject a Neo4j timeout after embedding; inject three Ollama failures; change the fake digest; delete during the write.

### S4: Entities with provenance (P2)

Graph links are stable and never outlive or out-reach their sources.

**Acceptance Criteria**

29. WHEN entities are linked THEN only allowlisted types SHALL be written; others SHALL be dropped and counted.
30. WHEN an entity or relation is written or touched from a chunk THEN its `source_chunk_ids` SHALL include that chunk.
31. WHEN a generation replaces another THEN the replaced chunks' ids SHALL leave provenance, and entities left with none SHALL be deleted.

**Independent test:** a chunk naming a `creature` and a `weapon`; replace the generation and confirm provenance moved.

### S5: Reindex to a new model profile (P2)

The operator moves the whole corpus, audio sessions included, to a new profile without mixed answers.

**Acceptance Criteria**

32. IF `model_profile` is not registered THEN the system SHALL return `422` `unknown_profile`.
33. WHEN a reindex starts THEN the system SHALL build a new generation for every active source — documents from their immutable copy, audio sessions from their active transcript and mapping — while the current generation keeps serving.
34. WHEN every source is processed THEN sources deleted meanwhile SHALL be skipped; IF any source failed and `force` is not set THEN nothing SHALL switch and the job SHALL end `failed` listing the sources; WITH `force` the switch SHALL proceed and the failed sources SHALL get `state: reindex_failed`, excluded from questions and listed.
35. WHEN the switch happens THEN every `Source.active_generation_id` and the `:ActiveGeneration` singleton SHALL change in one Neo4j transaction, and the PostgreSQL record SHALL be updated afterwards and reconciled from Neo4j at start-up.
36. WHILE a reindex runs, new `document.ingest` jobs SHALL stay `queued` with reason `reindex_in_progress` and a second reindex SHALL get `409`; IF the reindex job's lease expires and its attempts are exhausted THEN it SHALL end `failed` and the queued jobs SHALL resume.

**Independent test:** two documents and one audio session; reindex with a fake 1 024-dim profile; fail one document without and with `force`; kill the reindex worker three times.

### S6: Delete a document (P2)

A deleted document stops answering at once and leaves nothing behind, also when its campaign is deleted.

**Acceptance Criteria**

37. WHEN a document is deleted THEN the system SHALL, in one PostgreSQL transaction, set its state to `deleting` and write an audit row, then set `Source.state = deleting` in Neo4j before returning `202`, and request cancellation of its job.
38. WHILE a document is `deleting` every generation switch for it SHALL be refused (criterion 25) and a running worker SHALL stop at its next lease renewal.
    - deleted during its first ingestion, while embedding → no switch, job `cancelled`, the source never becomes `active`
39. WHEN no valid lease remains on its jobs THEN the purge SHALL remove the immutable copy and any upload object, every chunk and vector of every generation, its ids from provenance, entities left without source, and stored questions citing it (question-answering criterion 31), keeping the audit row.
40. WHEN RPG de Quinta calls `DELETE /api/v1/campaigns/{campaign_id}/documents` with a `SERVICE` token THEN the system SHALL apply criteria 37–39 to every document of the campaign; IF the token is not `SERVICE` for that campaign THEN `403`.

**Independent test:** delete a document mid-embedding on its first ingestion; delete one cited by a stored question; purge a campaign with two documents through the service route.

### S7: Observability (P2)

Operators see progress and failure by stage.

**Acceptance Criteria**

41. WHEN a job enters or leaves a stage THEN the system SHALL log `document_id`, `job_id`, stage, attempt, token count, duration and outcome.
42. WHEN a job ends THEN `GET /api/v1/jobs/{job_id}` SHALL report pages, blocks, chunks, embeddings, discarded noise, dropped entity candidates and `forced_split` count.

**Independent test:** ingest the SRD fixture and compare counters with its page count and the chunk rows written.

## Build order

1. Q8 spike: Docling, tokenizer and digest on the SRD 5.1 fixture.
2. S0 → S1 → S2 → S3 (a document becomes chunks questions can use).
3. Question answering S1 can start here; the audio plan reuses S0.
4. S6, S4, S5, S7.

## Out of scope

| Excluded | Why |
| --- | --- |
| OCR of scanned PDFs and images | needs its own model choice and benchmark (Q1) |
| JSON, CSV, EPUB, PPTX | not needed for rules and lore in v1 (Q1) |
| Players uploading documents | only the GM curates campaign material (Q5) |
| Graph entity quality evaluation | needs real fixtures and review |
| Production upload infrastructure on AWS | the S3 bucket and IAM come with the audio plan's Q12 work |
| A vector index | question answering ranks by exact cosine over filtered candidates |
| Per-user limits across many campaigns | the per-campaign quota and pending-upload cap bound one campaign; revisit if abused |

## Assumptions

| Assumption | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Shared corpus curated by the operator only | operator issuer; GMs only in their campaign | carried from the approved question-answering plan | y |
| `gm_only` corpus visibility for adventure books | corpus `public` or `gm_only` | carried from the approved question-answering plan | y |
| Formats in v1 | PDF with a text layer, DOCX, Markdown | rules and lore arrive in these; OCR later | y |
| Parser | Docling for PDF and DOCX, own Markdown parser; no PyMuPDF | MIT, keeps tables and layout; PyMuPDF is AGPL | y |
| Embedding model | EmbeddingGemma 300M (`embeddinggemma-v1` profile), Gemma terms | already in `docs/ingestion.md`; multilingual, small; confirmed or replaced by the question-answering Q8 evaluation | y |
| Long tables | split into row groups repeating the header | a table over 2 048 tokens cannot be embedded whole | y |
| Who adds campaign documents | the campaign's GM, as `campaign` or `dm_only` | house rules and lore belong to the campaign | y |
| Upload limits | 100 MB per file, 1 GB per campaign, 5 pending uploads per person | bounds storage per campaign | y |
| Ingestion during a reindex | new jobs wait until the switch | avoids writing to two generations at once | y |
| Reindex with failing sources | blocked unless the operator passes `force`; then the failing sources are hidden and listed | one bad file must not block everyone, nor silently disappear | y |
| Operator identity | a separate operator issuer with its own key, used by a CLI | RPG de Quinta has no admin role and its key must not be shared | y |

**Open questions:**
- Q8 `blocks` spike before S2: Docling on the SRD 5.1 PDF and a DOCX (headings, pages, two-column order, sidebars, stat blocks, tables, memory peak) offline from pre-fetched artifacts; 50 chunks embedded one per call, local tokenizer count against `prompt_eval_count` (must match); `GET /api/tags` digest before and after a re-pull.

## Answers

- Q0 revise this plan: "sim" (to: "Você aprova os planos de áudio e de question-answering como estão, e quer que eu revise agora o plano de ingestão de tokens?") - Assumptions (shared corpus, `gm_only`), criteria 8, 9
- Q1–Q7, Q9–Q11 accept the recommendations: "aprovado" (to: the list of open questions Q1–Q11, each with its recommendation) - Assumptions (formats, parser, embedding model, long tables, who adds campaign documents, upload limits, ingestion during a reindex, reindex with failing sources, operator identity), Landing doors 2, 3, 6, 9, 10, criteria 1, 4, 5, 8, 9, 14, 16, 22, 23, 32, 34, 36, Changes underneath (shared code); Q9 written into [question-answering](../question-answering/plan.md) and [audio session ingestion](../audio-session-ingestion/plan.md) `## Answers`

## Sources

- [Question answering plan](../question-answering/plan.md) — approved; delegation token, candidate filters, corpus curation (Q9 there), `gm_only` (Q5 there)
- [Audio session ingestion plan](../audio-session-ingestion/plan.md) — approved; upload pattern, object storage, lease, generation reuse
- [Ingestão e reindexação](../../../docs/ingestion.md) — chunk shape, invariants, safe reindex
- [Arquitetura C4](../../../docs/c4-architecture.md) — worker components, Neo4j model
- [ADR Neo4j como banco vetorial](../../../docs/adr/README.md)
- `rpg_de_quinta/backend/prisma/schema.prisma` — cascade deletion of campaigns
