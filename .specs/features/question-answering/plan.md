# Question answering for the RPG RAG

**Approved**: 2026-12-15 - user: "sim" (to: "Você aprova os planos de áudio e de question-answering como estão, e quer que eu revise agora o plano de ingestão de tokens?")
**Settled mid-build:** none
**Review:** pending
**Fix pass:** pending
**Break the plan:** round 1 - critical: 2 - C1 candidates were not limited to the active generation, to live sources or to the query model → candidate filter on active generation, source state and embedding model, with `deleting` mirrored to Neo4j (criterion 9); C2 `public` never meant "no campaign" and anyone could publish into it → corpus is `campaign_id` null, curated only by the operator, campaign chunks never enter another campaign's scope (8, Q9). High: H1 citation check only syntactic and gate passed on one shared word → per-sentence markers, gate on cosine only, support rate measured in Q8, overclaim removed (18, 20, 21); H2 user text parsed as Lucene syntax → terms escaped and joined (14); H3 `systemCode` free text and often null → shared code vocabulary, absent or unknown code searches every system (13, Q6); H4 public scope through an index over every chunk → exact scan for every scope (10); H5 GPU residency, single-slot hogging, embed contention, CPU offload → `keep_alive` 60 s, one question in flight per user, bounded ingestion batches, transcription window (4, 6, Q10); H6 mobile 20 s timeout → asynchronous ask-then-fetch (1, Q3); H7 logs outlived campaign and session deletion → deletion hook gates go-live here too, session purge removes logs (30, 31, Q11)

## Problem

The assistant's purpose is to answer questions about rules, lore and campaigns with
sources a person can check (README, `docs/c4-architecture.md` §1). Today nothing answers
a question: `services/rag-api/main.go` serves only `/healthz` and `/api/v1/status`. Every
feature that ingests content — [token ingestion](../token-ingestion/plan.md) and
[audio session ingestion](../audio-session-ingestion/plan.md) — produces chunks nobody
can ask about, and the audio plan's S7 waits on this route. A GM or player of RPG de
Quinta who wants to know a rule or what happened in session 4 still has to search books
and recordings by hand. The source gives no measured evidence beyond this.

When this ships, a GM or player asks a question from RPG de Quinta and, moments later,
gets an answer in Portuguese or English — the language that predominates in the question — in which every sentence carries a numbered source — book and
page, or session and time range — drawn only from what that person may see; when no
source is relevant, or the answer cannot be tied to one, they are told so. Whether each
sourced sentence is faithful to its source is measured before go-live (Q8), not
guaranteed by a check.

**Depends on:**

- [token ingestion](../token-ingestion/plan.md): `Chunk` nodes with text, embeddings,
  `visibility`, `campaign_id`, `system_code`, `generation_id`, source location, and the
  active generation per source and the `:ActiveGeneration` singleton with its model profile and digest (its criteria 14, 20, 24, 25, 35, door 6). Needed by S1.
- [audio session ingestion](../audio-session-ingestion/plan.md): only for session chunks,
  `TimeRangeLocation`, entity provenance (its door 8) and session deletion. This plan
  works without it and picks those up when they exist.
- RPG de Quinta: the delegation token of the audio plan's door 11, whose verifier
  token ingestion builds (its criterion 1, this plan's criterion 2); its side of the integration, including the deletion hook,
  gates go-live here too (Q11).

## Must never

| Must never | Mechanism | Criterion |
| --- | --- | --- |
| a player receives content of a `dm_only` session or chunk or another campaign's chunk, directly or through the graph | candidates restricted before ranking by campaign, role and visibility; campaign chunks only ever in their own campaign's scope; graph expansion only through provenance the caller may see; the context holds nothing else | 8, 10, 11 |
| content of one campaign, or text from an unvetted person, reaches every campaign's answers | the shared corpus is chunks with no `campaign_id`, ingested only by the operator with a `SERVICE` token; a campaign's own documents stay in that campaign's scope | 8 |
| a stale, replaced or deleted chunk answers a question | candidates only from the active generation of a source whose state is `active`, embedded with the query model; `deleting` is written to Neo4j before the deletion request returns | 9 |
| a player learns that hidden content exists | the no-answer result is identical whether content is hidden or absent | 12 |
| a source's text makes the model reveal what the caller may not see | the model receives only the candidate-filtered context, has no tools and no other access | 10 |
| an answer cites a source it was not given, or carries a sentence with no source | markers checked against the context; sentences without a valid marker removed; nothing left → no-answer | 19, 20, 21 |
| a question is embedded with a model other than the one that built the candidates | candidates filtered to the query model; no compatible generation → `index_incompatible` | 9, 23 |
| a caller acts with a campaign role it does not hold, or reads another person's answer | delegation token verified; campaign and role only from its claims; results readable only by the asker | 2, 5, 7 |
| question logs outlive 30 days, their campaign, or a session they quote | daily purge; campaign purge route; session purge removes rows citing it | 29, 30, 31 |
| question traffic starves the GPU shared with transcription | one generation at a time; one question in flight per user; generation model unloaded after 60 s idle; bounded queue wait | 4, 6, 26, 27 |
| user text breaks or rewrites the full-text query | the full-text query is built from escaped terms, never from raw input | 14 |

## External behavior

| Behavior relied on | Verified by | Evidence |
| --- | --- | --- |
| Neo4j 2025.10.1 Community (`neo4j:2025.10-community`): `db.index.vector.queryNodes` returns the top-k nearest **before** any `WHERE`, so filtering after it can return nothing even when allowed nodes exist | sandbox | 2026-12-15, throwaway `:SpikeQ` nodes in the dev cluster: 45 `dm_only` nodes nearest the query and 5 `campaign` nodes; k=10 → 10 hits, 0 `campaign`; k=50 → 5; exact filtered scan → 5. All test nodes and indexes deleted; database verified back to 0 nodes |
| exact cosine over a property-indexed candidate set is fast enough per scope | sandbox | 2026-12-15, 768-dim random vectors, dev heap: about 0.37 s (cold, profiled) for 2 500 candidates, 0.50 s (warm) for 15 000, 1.26 s for 40 000 |
| Neo4j Community offers full-text indexes with the `brazilian` analyzer | sandbox | 2026-12-15: `db.index.fulltext.listAvailableAnalyzers()` lists `brazilian` and `portuguese`; a `brazilian` index matched "O mago conjura Bola de Fogo" for "bolas fogo". `db.index.fulltext.queryNodes` is deprecated in Cypher 25 from 2026.10 (https://neo4j.com/docs/cypher-manual/current/indexes/semantic-indexes/full-text-indexes/) — the plan stays on Cypher 5 with the 2025.10 image |
| Ollama `POST /api/embed` takes `model` and `input` (string or array), returns `embeddings`, and truncates over-long input unless `truncate: false` | doc | https://docs.ollama.com/api/embed — "If true, truncate inputs that exceed the context window. If false, returns an error."; read 2026-12-15 |
| Ollama `POST /api/chat` streams by default; with `stream: false` returns `message.content`, `done_reason`, `prompt_eval_count`, `eval_count`; `options` takes `temperature`, `num_predict`, `num_ctx`, `seed`; a model stays loaded 5 min unless `keep_alive` says otherwise | doc | https://docs.ollama.com/api/chat; https://docs.ollama.com/faq — "By default models are kept in memory for 5 minutes before being unloaded"; read 2026-12-15. A missing model's status code is not documented, so any non-2xx is `model_unavailable` (criterion 24) |
| RPG de Quinta: `Campaign.systemCode` is optional free text (`dnd5e` in tests, `dnd_5e` as a display fallback); `User.role` has only `PLAYER`/`GM`, no platform admin; the mobile client gives up after 20 s | doc | `rpg_de_quinta/backend/prisma/schema.prisma:26,108`, `backend/src/campaigns/useCases/createCampaign/CreateCampaignUseCase.ts:27`, `mobile/lib/core/network/api_client.dart:28` (`receiveTimeout: Duration(seconds: 20)`); read 2026-12-15 |
| Ollama stops generating when the caller abandons the request at the 90 s timeout | assumed | not documented. `blocks go-live` Q8 checks it; until then the generation slot is released only when Ollama returns or the connection closes |
| the chosen generation model fits beside the embedding model on the shared 8 GB RTX 3070, answers in Portuguese, follows the per-sentence `[n]` instruction, and its sourced sentences are faithful to their sources | assumed | `blocks go-live` Q8 evaluation run |

## Shape

Reuses the Authorization Service, Retrieval Service, Context Builder, Citation Builder and
Ollama client named in `docs/c4-architecture.md` §3 (none built yet), the token-ingestion
`Chunk`, `EmbeddingGeneration` and job runner pattern, and the audio plan's delegation
token and entity provenance. Every rule that changes what a user sees — scope, visibility,
generation and state filters, ranking and merge, the relevance gate, citation checks,
rate limits — runs in the application layer of `rag-api` behind ports (`EmbeddingPort`,
`GenerationPort`, `RetrievalPort`, `QuestionStore`, `RateLimiter`, `TokenVerifier`), where
Go unit tests reach it with fakes and no Ollama or Neo4j.

1. RPG de Quinta backend posts `question` and optional `campaign_id` with a delegation token -> `rag-api` (exists) -> `TokenVerifier` (door 3) checks key, issuer, audience and lifetime and yields user, campaign, role and system code
2. `AskQuestionUseCase` (new) validates the question, enforces one question in flight per user and the per-minute limit, stores it as `queued` in `QuestionStore` (door 7) and returns `202` with `question_id`
3. `AnswerWorker` (new), one at a time, takes the oldest `queued` question; asks `AuthorizationService` (new) for the scope: campaign chunks allowed for the role, plus corpus chunks (no campaign) for the system code
4. `AnswerWorker` (new) reads model, query prefix and digest from Neo4j `:ActiveGeneration`, checks the digest against the loaded model, and embeds the question with that prefix through `EmbeddingPort` -> `OllamaClient` (new)
5. `RetrievalPort` (door 5) -> `Neo4jRetrieval` (new) builds the candidate set first — scope, active generation of an `active` source, query model — then ranks it by exact cosine and by full-text over escaped terms (door 4), and expands one hop through entities whose provenance the caller may see
6. `RetrievalService` (new) merges by reciprocal rank fusion and applies the relevance gate; nothing relevant → no-answer result, no generation
7. `ContextBuilder` (new) numbers up to 8 chunks `[1]`..`[n]` within 4 000 tokens
8. `GenerationPort` -> `OllamaClient` (new) runs the pinned model with the versioned prompt and `keep_alive` 60 s (door 6)
9. `CitationBuilder` (new) keeps valid markers, drops sentences without one, builds labels from metadata, or turns the result into a no-answer (door 2)
10. out: the result is stored on the question (`answered` or `failed`); RPG de Quinta fetches it with GET /api/v1/questions/{id} (door 1) and delivers it to the app

```mermaid
flowchart LR
    RQ["RPG de Quinta backend"] -->|1. question + token| API["rag-api (exists) → TokenVerifier (door 3)"]
    API -->|2. validate, limits| AQ["AskQuestionUseCase (new)"]
    AQ -->|2. 202 question_id| ST["QuestionStore (door 7)"]
    ST -->|3. oldest queued| AW["AnswerWorker (new) → AuthorizationService (new)"]
    AW -->|4. embed| OL["OllamaClient (new)"]
    AW -->|5. candidates first, then rank| RET["RetrievalPort (door 5) → Neo4jRetrieval (new)"]
    RET -->|6. RRF + gate| RS["RetrievalService (new)"]
    RS -->|7. numbered context| CB["ContextBuilder (new)"]
    CB -->|8. pinned model, keep_alive 60 s| OL
    OL -->|9. per-sentence markers| CIT["CitationBuilder (new)"]
    CIT -->|10. answered / failed| ST
    RQ -->|10. GET result| API
```

**Changes underneath**

| Front | What changes |
| --- | --- |
| domain | visibility read rule: in a campaign, `PLAYER` sees `campaign`; `GM` also `dm_only`; in the corpus (no `campaign_id`), everyone sees `public` and a caller who is `GM` of the asked campaign also sees `gm_only` (adventure books) |
| domain | `public` stops being a campaign value: inside a campaign, "for the players" is `campaign` |
| stored data | Neo4j `Source` nodes gain `state` (`active`, `deleting`) and `active_generation_id`; `Chunk` needs `generation_id`, `campaign_id`, `system_code`; full-text index `chunk_text_ft` (`brazilian`); range indexes on `Chunk.campaign_id`, `Chunk.system_code`, `Chunk.generation_id`; PostgreSQL gains `questions`; nothing to backfill (no chunks exist yet) |
| readers | RPG de Quinta reads the ask/fetch contract (door 1) and pushes results to the app; the audio plan's S7 adds session filters to `POST /api/v1/questions` |
| shared code | token-ingestion: `Neo4jWriter` writes the chunk properties above and flips `Source.active_generation_id` atomically; `POST /api/v1/documents` accepts a document without `campaign_id` only from an `OPERATOR` token of the operator issuer, and campaign documents only as `campaign` or `dm_only` (its criteria and surface, before its build); `EmbeddingGenerator` sends at most 32 chunks per call |
| shared code | audio plan: door 9 (`deleting`) also sets `Source.state = deleting` in Neo4j before `DELETE` returns; its S8 purge calls `QuestionStore.deleteCitingSource`; its door 11 gains `campaign_system_code`; its criterion 53 is delivered here |
| shared code | `system_code` vocabulary shared with RPG de Quinta (`dnd5e`, `tormenta20`, `ordem_paranormal`, `savage_worlds`…), kept in one table in `rag-api`; RPG de Quinta's spellings are normalized there (`dnd_5e` → `dnd5e`) |
| shared code | `docs/c4-architecture.md` §8 "filtros finais de visibilidade" becomes "candidatos filtrados antes do ranking"; updated with this plan |
| infrastructure | `ollama` pulls the model chosen in Q8; `rag-api` gets model names, the RPG de Quinta public key, `MIN_RELEVANCE` and the answer worker |

Data:

```mermaid
erDiagram
    Question }o--o{ Chunk : "cited"
    Question }o--o{ Source : "cites"
    Source ||--o{ Chunk : "contains"
    Chunk }o--|| EmbeddingGeneration : "belongs to"
    Chunk }o--o{ Entity : "mentions (provenance)"
```

New: `Question` with its cited chunk and source ids; `Source.state`, `Source.active_generation_id`;
the full-text and range indexes. One-way constraints: a question row references chunk and
source ids, never copies of chunk text (door 7).

```mermaid
stateDiagram-v2
    [*] --> queued : POST questions
    queued --> running : answer worker picks it
    queued --> failed : not started within 2 min (busy)
    running --> answered : answer or no-answer stored
    running --> failed : model_unavailable / generation_timeout / index_incompatible / retrieval_unavailable
    answered --> [*] : purged at 30 days, campaign purge or session purge
    failed --> [*] : purged at 30 days
```

## Surface

| Route | In | Out | Status | Who |
| --- | --- | --- | --- | --- |
| `POST /api/v1/questions` | `question` (1–1 000 chars), optional `campaign_id`; the audio plan adds `session_number`, `session_range` | `question_id`, `status: queued` | `202`, `400` `invalid_question`, `401`, `403`, `429` `rate_limited` / `question_in_progress` | RPG de Quinta backend with a user's delegation token; with `campaign_id`, only a `GM` or `PLAYER` of that campaign, others `403`; without, any valid token |
| `GET /api/v1/questions/{id}` | question id | `status` (`queued`, `running`, `answered`, `failed`); when `answered`: `language`, `answer`, `citations[]` (`marker`, `label`, `source_type`, `system_code`, `document_id` or `session_id`, `location`), `no_answer`, `no_answer_reason`, `generation`; when `failed`: `error.code` | `200`, `401`, `404` | only the user who asked (`sub` of the asking token); anyone else `404` |
| `DELETE /api/v1/campaigns/{campaign_id}/questions` | campaign id | nothing | `204`, `401`, `403` | RPG de Quinta backend with a `SERVICE` token for that campaign; user tokens `403` |

## Landing

| One-way door | Literal shape | Alternative rejected |
| --- | --- | --- |
| 1. ask-then-fetch contract | `POST /api/v1/questions` → `202 {question_id, status}`; `GET /api/v1/questions/{id}` → `{status, language?: "pt" \| "en", answer?, citations?, no_answer?, no_answer_reason?: "no_relevant_sources" \| "unsupported_answer", generation?, error?: {code}}` | one synchronous response — the RPG de Quinta mobile client gives up at 20 s and a local answer takes longer; streaming — RPG de Quinta would have to proxy a stream through its API and realtime gateway |
| 2. citation markers | every sentence of `answer` ends with one or more `[n]`; `citations` lists only cited chunks, in first-appearance order; labels `[<source_title> · p. <a>–<b>]` (or `p. <a>`), `[<source_title> · <heading path>]` for chunks without pages (DOCX, Markdown), and `[Sessão <n> · HH:MM:SS–HH:MM:SS]` | model-written labels — it invents pages and titles; markers optional per sentence — uncited claims pass as sourced |
| 3. delegation token verifier | the verifier of token ingestion (its door 10), which knows two issuers: `rpg-de-quinta` and `atdm-operator`, each with its own Ed25519 public key; question routes need a `GM` or `PLAYER` role, so an `OPERATOR` token gets `403` (criterion 5); requires `aud: atdm-rag-api`, `exp` − `iat` ≤ 60 s; claims `sub`, `campaign_id?`, `campaign_role?`, `campaign_system_code?`, `campaign_member_ids?`, `jti` (audio door 11 plus `campaign_system_code`) | sharing RPG de Quinta's HS256 `JWT_SECRET` — the RAG could mint app logins |
| 4. Portuguese full-text index and query | `CREATE FULLTEXT INDEX chunk_text_ft FOR (c:Chunk) ON EACH [c.text] OPTIONS {indexConfig: {`fulltext.analyzer`: 'brazilian'}}`; queries built from the question's words with every Lucene special character escaped, joined with `OR` | `standard-no-stop-words` — misses Portuguese plural and accent variants; passing the question as query syntax — `?`, `/`, `"` and `*` change or break it |
| 5. candidates before ranking | `RetrievalPort.candidates(scope, query_vector, query_terms)`: `MATCH (s:Source {state: 'active'})-[:CONTAINS]->(c:Chunk) WHERE c.generation_id = s.active_generation_id AND c.embedding_model = $query_model AND <scope>`; `$query_model` and the query prefix come from Neo4j `:ActiveGeneration`; ranked by exact cosine for every scope; a second Strategy for Neo4j filtered vector search when the image has it | vector index first, filter after — measured: nothing returned when the nearest chunks are hidden; an index over every chunk for the corpus — other campaigns crowd out the corpus |
| 6. pinned model and versioned prompt | generation model name and digest, `prompt_version`, `temperature` 0.2, `num_predict` 512, `num_ctx` 8 192, `keep_alive` 60 s, `seed` derived from `question_id`; all recorded with each answer | "latest" tags — answers change silently; default 5 min residency — keeps ~3–4 GB on the shared 8 GB GPU between questions |
| 7. question store | `questions(id, user_id, campaign_id, question, status, answer, cited_chunk_ids, cited_source_ids, no_answer_reason, error_code, embedding_model, generation_model, prompt_version, latency_ms, created_at)`; purged at 30 days, on campaign purge and on session purge | no store — nothing to fetch asynchronously and nothing to evaluate; storing chunk text — copies `dm_only` text outside its filter |

- Nothing else in this change is hard to reverse

## Criteria

### S1: Ask, then fetch a cited answer (P1)

A member asks from RPG de Quinta, gets an id at once, and fetches an answer with numbered sources.

**Acceptance Criteria**

1. WHEN a valid token posts a question THEN the system SHALL return `202` with `question_id` and `status: queued`, and WHEN the asker fetches it after the worker finishes THEN `status` SHALL be `answered` with `answer`, `citations`, `no_answer` and `generation`.
2. IF the token is missing, signed by another key, expired, has another audience, or lives longer than 60 s THEN the system SHALL return `401` and SHALL call neither Neo4j nor Ollama.
   - foreign key → 401; `aud: rpg-de-quinta` → 401; `exp` − `iat` = 300 s → 401; valid → 202
3. IF `question` is empty, only spaces, or longer than 1 000 characters THEN the system SHALL return `400` `invalid_question`.
   - 1 000 characters → 202; 1 001 → 400
4. IF the user already has a question `queued` or `running` THEN the system SHALL return `429` `question_in_progress`.
5. IF the token's `campaign_id` differs from the request's `campaign_id`, or carries no `GM`/`PLAYER` role THEN the system SHALL return `403`.
6. WHEN the context is built THEN it SHALL hold at most 8 chunks and 4 000 tokens, and the generation call SHALL send `stream: false`, `temperature` 0.2, `num_predict` 512, `num_ctx` 8 192, `keep_alive` 60 s and the pinned model.
7. IF a user fetches a question asked by another user THEN the system SHALL return `404`.

**Independent test:** with fake Ollama and seeded Neo4j, post "Quanto dano causa Bola de Fogo?" over a fixture rulebook, run the worker, fetch it, and confirm shape, markers and the page label; fetch it with another user's token → 404.

### S2: Scope, generation and visibility (P1)

Each person retrieves only current content their role in the campaign allows.

**Acceptance Criteria**

8. WHEN `campaign_id` is sent THEN candidates SHALL be that campaign's chunks allowed for the role plus corpus chunks (no `campaign_id`) of `campaign_system_code`; WHEN it is not sent THEN candidates SHALL be corpus `public` chunks only; a chunk with a `campaign_id` SHALL never be a candidate for another campaign or for a question without campaign.
   - `PLAYER` of A → A's `campaign` + corpus `public` of A's system; `GM` of A → also A's `dm_only` and corpus `gm_only`; `PLAYER` of B → none of A's chunks, whatever their visibility; no campaign → corpus `public` only
9. WHEN candidates are built THEN they SHALL include only chunks of their source's active generation, whose source has `state: active`, and whose `embedding_model` equals the query model.
   - after a speaker patch switches a session to generation g2 → no g1 chunk is a candidate; a session for which `DELETE` has returned `202` → none of its chunks; a parallel 1 024-dim reindex generation not yet active → none of its chunks
10. WHEN the nearest chunks to a question are all hidden from the caller THEN the system SHALL still rank the allowed chunks, because candidates are filtered before ranking.
    - 45 `dm_only` chunks nearest and 5 `campaign` chunks, asked by a `PLAYER` → the 5 reach the context, no `dm_only` does
11. WHEN graph expansion runs THEN it SHALL add a chunk only through an entity with at least one `source_chunk_id` the caller may see, and only chunks that are themselves candidates.
12. IF no allowed chunk is relevant THEN the stored result SHALL be identical whether relevant hidden chunks exist or not.
    - `PLAYER` asks about an NPC that appears only in a `dm_only` session, and about an NPC that does not exist → identical results
13. IF `campaign_system_code` is absent or not in the vocabulary THEN corpus candidates SHALL span every system and each citation SHALL carry its `system_code`; RPG de Quinta spellings SHALL be normalized before matching.
    - `dnd_5e` → matches `dnd5e` chunks; absent → all systems; `homebrew_x` → all systems

**Independent test:** seed campaigns A and B, a corpus with two systems, a patched session and a `deleting` session; ask as each role and compare candidate ids with the expected sets; replay the 45/5 case.

### S3: Hybrid retrieval (P1)

Exact terms and related entities are found, not only semantically close text.

**Acceptance Criteria**

14. WHEN retrieving THEN the system SHALL take the top 20 by cosine and the top 20 by full-text from the same candidates, merge them by reciprocal rank fusion with k = 60, and build the full-text query from the question's words with every Lucene special character escaped.
    - "Bola de Fogo?" → matches the "Bola de Fogo" chunk; "CA/AC", a lone `"`, a leading `*` → no error, terms searched literally
15. WHEN the merged top chunks mention entities THEN the system SHALL add up to 4 chunks reached in one hop, under criterion 11.
16. WHEN the same question runs twice on the same active generations THEN the ordered context chunk ids SHALL be identical.
17. IF Neo4j fails THEN the question SHALL end `failed` with `retrieval_unavailable`.

**Independent test:** a fixture where the exact-term chunk is semantically far; questions ending in `?` and containing `/` and `"`; run twice and compare ids.

### S4: No answer instead of an invented one (P1)

When no source is relevant, the person is told so and no text is generated.

**Acceptance Criteria**

18. IF no candidate reaches `MIN_RELEVANCE` cosine THEN the system SHALL not call the generation model and SHALL store `no_answer: true`, `no_answer_reason: "no_relevant_sources"`, empty `citations` and `answer` "Não encontrei isso nas fontes disponíveis para você."; a full-text match alone SHALL not pass the gate.
    - "Qual a capital da França?" over an RPG-only fixture where "capital" appears in lore → no generation, the no-answer text

**Independent test:** the example above with a counting fake for the generation port.

### S5: Citation integrity (P1)

Every sentence shown carries a source the model was given; labels come from metadata.

**Acceptance Criteria**

19. WHEN the model answers THEN the system SHALL keep only `[n]` markers with 1 ≤ n ≤ context size and list in `citations` only the cited chunks in first-appearance order.
    - context of 5, markers `[2]`, `[7]`, `[2]`, `[1]` → `[7]` removed; citations `[2, 1]`
20. WHEN a sentence of the answer has no valid marker THEN the system SHALL remove that sentence.
    - "Paris é a capital. [1] Isso é tudo." → "Paris é a capital. [1]"
21. IF no sentence remains THEN the system SHALL store "Não consegui fundamentar uma resposta baseando-me nas fontes.", `no_answer: true`, `no_answer_reason: "unsupported_answer"` and empty `citations`.
22. WHEN a citation is built THEN its label SHALL come from chunk metadata: `[<source_title> · p. <a>–<b>]`, `[<source_title> · p. <a>]` when one page, `[<source_title> · <heading path>]` when the chunk has no page, or `[Sessão <n> · HH:MM:SS–HH:MM:SS]`.
    - pages 190–191 → `[Manual do Jogador · p. 190–191]`; a Markdown chunk under "Combate › Iniciativa" → `[Regras da Casa · Combate › Iniciativa]`; 3 725.4 s to 3 851 s of session 3 → `[Sessão 3 · 01:02:05–01:04:11]`

**Independent test:** feed the Citation Builder fixed model outputs (valid, out-of-range, uncited sentences, none) and compare text, citations and labels.

### S6: Compatibility and failures (P1)

Failures end visibly and never as an answer.

**Acceptance Criteria**

23. WHEN a question is embedded THEN the query model, prefix and digest SHALL come from Neo4j `:ActiveGeneration`; IF the loaded model's digest differs from it, or no candidate generation matches the query model while chunks exist in scope, THEN the question SHALL end `failed` with `index_incompatible` and no model call.
24. IF Ollama returns a non-2xx status THEN the question SHALL end `failed` `model_unavailable`; IF embedding takes over 30 s or generation over 90 s THEN `failed` `generation_timeout`.
25. IF the scope has no chunks at all THEN the system SHALL store the S4 no-answer result.

**Independent test:** fake Ollama returning 404, 500 and a 95 s delay; a scope whose only generation is 1 024-dim.

### S7: Load on the shared GPU (P2)

Questions are served fairly and cannot hold the GPU shared with transcription.

**Acceptance Criteria**

26. IF a user posts more than 10 questions within 60 s THEN the system SHALL return `429` `rate_limited` with `Retry-After`.
    - 10th question in 60 s → 202; 11th → 429
27. WHILE a question is answered, others SHALL wait in arrival order, one generation at a time, and IF a question is not started within 2 min of being queued THEN it SHALL end `failed` with `busy`.

**Independent test:** a fake generation that holds for 3 min; three users' questions; confirm order and one `busy`.

### S8: Question store retention (P2)

Answers stay fetchable for a limited time and leave with their campaign or session.

**Acceptance Criteria**

28. WHEN a question ends THEN the system SHALL store the question, the result, cited chunk and source ids, user, campaign, model identities, prompt version and latency, and SHALL store no chunk text.
29. WHEN the daily purge runs THEN it SHALL delete question rows older than 30 days and only those.
    - 31 days old → deleted; 29 days old → kept
30. WHEN RPG de Quinta calls `DELETE /api/v1/campaigns/{campaign_id}/questions` with a `SERVICE` token THEN the system SHALL delete every question of the campaign and return `204`; IF the token is a user token THEN `403`.
31. WHEN a session or document is purged THEN the system SHALL delete every question row whose `cited_source_ids` contains it.

**Independent test:** rows at 29 and 31 days; a campaign purge with service and GM tokens; purge a session cited by two questions and confirm both rows are gone.

### S9: Answer language follows the question (P1)

A question asked mostly in English is answered in English; otherwise in Portuguese.

**Acceptance Criteria**

32. WHEN a question is stored THEN the system SHALL set its language to `en` if English marker words outnumber Portuguese ones, and to `pt` otherwise, counting from fixed word lists of each language.
    - "How does initiative work?" → `en`; "Como funciona a iniciativa?" → `pt`; "Como funciona o spell Fireball?" → `pt`; "Fireball?" (no marker words) → `pt`; "What is a Bola de Fogo?" → `en`
33. WHEN the language is `en` THEN the prompt SHALL ask for an English answer, session labels SHALL read `[Session <n> · HH:MM:SS–HH:MM:SS]`, and the no-answer texts SHALL be "I couldn't find this in the sources available to you." and "I couldn't ground an answer in the sources."; WHEN it is `pt` THEN the Portuguese texts of criteria 18 and 21 and the `Sessão` label apply; the result SHALL carry `language`.

**Independent test:** the five example questions give the listed languages; an `en` question with no relevant source stores the English no-answer text; an `en` session citation uses `Session`.

## Build order

1. Token ingestion (dependency), with the shared-code changes above.
2. S1 → S2 → S5 → S4 → S6 (a safe answer end to end).
3. S3, S7, S8.
4. Before go-live: Q8 evaluation run, and the RPG de Quinta side with its deletion hook (Q11).

## Out of scope

| Excluded | Why |
| --- | --- |
| Multi-turn conversation | each question stands alone in v1 |
| Streaming answers | ask-then-fetch fits RPG de Quinta's proxy and mobile timeout (Q3) |
| Spoiler levels beyond visibility (chapters a player has not reached) | needs per-campaign progress RPG de Quinta does not model; adventure books go in the corpus as `gm_only` (Q5) |
| A cross-encoder reranker | `docs/c4-architecture.md` §8 calls it optional |
| A history screen or listing of past questions | results are fetched by id only |
| Session filters `session_number` / `session_range` | added by the audio plan's S7 |
| Neo4j filtered vector search | needs an image upgrade; door 5 leaves room for it |
| Semantic verification that each sentence matches its source | needs a second model pass on the shared GPU; faithfulness is measured in Q8 instead |

## Assumptions

| Assumption | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Answer language | Portuguese or English, the one that predominates in the question; Portuguese when tied or unclear | the user asked for it; RPG de Quinta players write mostly in Portuguese | y |
| English no-answer texts | "I couldn't find this in the sources available to you." and "I couldn't ground an answer in the sources." | translations of the two approved Portuguese texts | y |
| Answer delivery | ask-then-fetch; RPG de Quinta pushes the result to the app through its realtime gateway or polls | the mobile client gives up at 20 s | y |
| Question store | 30 days, readable only by the asker by id, deleted with campaign or cited session | asynchronous delivery and evaluation | y |
| Spoilers | visibility only; adventure books in the corpus as `gm_only` | no progress model in RPG de Quinta | y |
| System scope | corpus of the campaign's system; absent or unknown code → all systems with the system on each citation | `systemCode` is optional free text | y |
| Limits | one question in flight per user, 10 per minute, 2 min queue limit | fairness on a single generation slot | y |
| Who curates the shared corpus | only the operator, with an `OPERATOR` token from its own issuer (token ingestion door 10); RPG de Quinta users add documents only to their own campaign | RPG de Quinta has no platform admin role, and a GM's upload must not reach other campaigns | y |
| Generation model | a 4B-class instruct model, quantized, ≤ 3.5 GB of VRAM, chosen in Q8 | must share the 8 GB GPU | y |

**Open questions:**
- Q8 `blocks go-live` evaluation run: 30 fixture questions (Portuguese and English) with expected sources, on the shared GPU, comparing 2–3 small models; record the share of sourced sentences judged faithful (go-live needs ≥ 90 %), calibrate `MIN_RELEVANCE`, measure latency with and without a transcription running, and check that Ollama stops when a request is abandoned.
- Q11 `blocks go-live` the RPG de Quinta side (audio plan Q14) includes the campaign deletion hook with retries until the RAG confirms, and gates this plan's go-live too. Agreed by the user; it is a task for the RPG de Quinta plan, not a pending decision.

## Answers

- Q0 write this plan: "confirmo o token de delegação, escreva o plano question-answering" - Landing door 3, criterion 2
- Q1 language: "não poderão ser feitas em portugues ou ingles a depender da linguaguem predominante na pergunta" - criteria 32, 33, Assumptions (answer language)
- Q2 no-answer texts: "\"Não encontrei isso nas fontes disponíveis para você.\" \"Não consegui fundamentar uma resposta baseando-me nas fontes.\"" - criteria 18, 21
- Q3 ask-then-fetch: "sim" - criteria 1, 7, Assumptions (answer delivery)
- Q4 question store: "sim" - criteria 28, 29, 30, 31, Assumptions (question store)
- Q5 spoilers: "sim" - criterion 8, Assumptions (spoilers)
- Q6 system scope: "sim" - criterion 13, Assumptions (system scope)
- Q7 limits: "sim" - criteria 4, 26, 27, Assumptions (limits)
- Q9 corpus curation: "sim" - criterion 8, Assumptions (who curates the shared corpus)
- Q12 English no-answer texts: "mensagens em inglês ok" - criterion 33, Assumptions (English no-answer texts)
- Q10 transcription window: "sim, transcrição só de madrugada" - audio plan criterion 56; question latency in Q8 is measured outside the window
- Q11 deletion hook: "sim" - criterion 30, Open questions Q11
- Q13 generation model: "sim" (to: "Confirma o modelo que escreve as respostas como um modelo de uns 4B de parâmetros, com até 3,5 GB de memória de vídeo, escolhido na avaliação da Q8?") - Assumptions (generation model), Open questions Q8
- token-ingestion Q9 changes to this plan: "aprovado" (to: the token-ingestion recommendations, Q9: query prefix, query model and digest from `:ActiveGeneration`, label for chunks without pages, operator issuer in door 3) - Shape step 4, Changes underneath (domain, shared code), Landing doors 2, 3, 5, Must never (player row), criteria 8, 22, 23, Assumptions (who curates the shared corpus)

## Sources

- [Arquitetura C4](../../../docs/c4-architecture.md) — actors, API components, hybrid search (§8), non-negotiable decisions (§10)
- [Token ingestion plan](../token-ingestion/plan.md) — chunks, generations, compatibility
- [Audio session ingestion plan](../audio-session-ingestion/plan.md) — delegation token (door 11), entity provenance (door 8), session deletion (door 9)
- [Ingestão e reindexação](../../../docs/ingestion.md) — chunk shape, `embeddinggemma` 768
- `rpg_de_quinta/backend/prisma/schema.prisma`, `mobile/lib/core/network/api_client.dart` — roles, `systemCode`, client timeout
