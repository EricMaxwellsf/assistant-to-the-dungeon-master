# Audio session ingestion for the RPG RAG

**Approved**: 2026-12-15 - user: "sim" (to: "Você aprova os planos de áudio e de question-answering como estão, e quer que eu revise agora o plano de ingestão de tokens?")
**Settled mid-build:** none
**Review:** pending
**Fix pass:** pending
**Break the plan:** round 1 - critical: 2 - C1 deleting a session mid-job resurrected its chunks and left entities behind → `deleting` tombstone, fenced writes refused while deleting, cancel from any non-terminal stage, entity provenance removed with the session (criteria 43–45); C2 `source_key` not tied to caller or campaign and no upload path → scoped presigned upload with single-use `upload_id` (1, 2, 6). High: H1 token-ingestion idempotency would swallow patches → audio key and generation-scoped chunk ids (30); H2 campaign-wide label mapping wrong across sessions → mapping bound to one transcript generation (23, 26, Q11); H3 two-store heartbeat loses or doubles jobs → single PostgreSQL lease with epoch fencing and a reaper (12–14); H4 OOM kills bypass retry count → attempts in PostgreSQL, stage timeouts, no download after `transcribed` (16–18); H5 entities from `dm_only` sessions reachable → entity provenance filtered in-query (39); H6 MinIO community edition archived → storage port, app-side sweeper, store choice is `blocks` Q10 (22); H7 identity and membership do not exist → explicit dependency, `blocks` Q9; H8 voice data exposure → `dm_only` default, visibility change route, per-member consent (7, 42), player erasure is `blocks go-live` Q5

## Problem

A campaign's narrative continuity lives in its recorded sessions: 5–7 hour audio files
with a DM and several players speaking. Today the assistant cannot answer what happened
in a session, what the group decided or who said what, because nothing turns those
recordings into retrievable, cited text. The DM pays for it by re-listening to hours of
audio or relying on memory between sessions. The source gives no measured evidence beyond
the session length and speaker count above.

When this ships, a DM uploads a session recording once, and the DM and, when the DM
allows, the players of that campaign can ask questions about it and get answers cited as
`[Sessão N · HH:MM:SS–HH:MM:SS]`, with speakers named, while DM-only sessions and
everything derived from them stay hidden from players.

**Depends on** (no slice starts before its dependency is committed):

- [token ingestion](../token-ingestion/plan.md): `TextNormalizer`, `SemanticChunker`,
  `ChunkMetadataBuilder`, `EntityLinker`, `EmbeddingGenerator`, `Neo4jWriter`,
  `PostgresWriter`, the `IngestionJob` state machine, `EmbeddingGeneration` and the
  generation switch. None exists today (`services/rag-ingestion/main.py` answers only
  `/healthz` and `/api/v1/status`). Needed by S1.
- identity and campaign membership come from **RPG de Quinta**, the app that uses this
  assistant: `Campaign.id` is `campaign_id`, `CampaignMember.role` `GM` is the DM and
  `PLAYER` a player, `CampaignSession.sessionNumber` is `session_number`
  (`rpg_de_quinta/backend/prisma/schema.prisma`). The RAG keeps no users or memberships:
  it reads them from a delegation token the RPG de Quinta backend signs on each call
  (door 11, S12). Tests here use a test signing key. The RPG de Quinta side — issuing the
  token, the routes that call the RAG, the deletion hook and the screens — is a plan in the
  `rpg_de_quinta` repository, needed before go-live (Q14).
- the question route `POST /api/v1/questions`. Needed by S7. Owner: a `question-answering`
  plan in this repository (Q9).

In this plan, "the DM of the campaign" means a caller whose delegation token carries
`campaign_role: GM` for that `campaign_id`, and "a member" one with `GM` or `PLAYER`.

## Must never

| Must never | Mechanism | Criterion |
| --- | --- | --- |
| a player reaches content of a `dm_only` session, or anyone reaches another campaign's session, through a chunk or through the graph | `visibility` on every chunk and source-chunk provenance on every entity and relation created from a session, both filtered inside the Neo4j query by the Authorization Service | 37, 38, 39 |
| a recording uploaded for one campaign is ingested into another, or a client holds credentials to the audio bucket | uploads only through a presigned PUT scoped to `raw-audio/<campaign_id>/<upload_id>`; `upload_id` single-use and bound to campaign and uploader | 1, 2, 6 |
| a recording is ingested without the recorded members having agreed | upload refused unless `consent_confirmed: true` and `consenting_member_ids` are members of the campaign; stored with who and when | 7 |
| a session's transcript, chunks, vectors or derived entities outlive a deletion request, including when a job is mid-run | `deleting` tombstone set first; every promotion, publish and generation switch checks it in the same transaction; deletion runs once no lease is valid and removes entities whose only sources were the session | 43, 44, 45 |
| a failed speaker correction or re-transcription destroys the working chunks | idempotency key and chunk ids scoped to the new generation; atomic switch; previous generation active until then | 30, 34 |
| raw audio is deleted before its transcript is safely stored | explicit delete only after the `TranscriptGeneration` file and row are persisted | 19, 20 |
| two workers write the same job, or a stale worker overwrites a newer one | single PostgreSQL lease with an epoch; every write carries the epoch and a stale epoch is rejected; a worker that cannot renew kills its stage | 12, 13, 14 |
| a failing job retries forever and starves the GPU | attempts per stage persisted in PostgreSQL on lease acquisition, process kills included; stage timeout | 16, 17 |
| a transcription exhausts the shared GPU and takes Ollama down with it (time-slicing shares one fault domain) | VRAM admission check before each GPU stage against the requirement measured in Q7; whisperX `int8`; Ollama limited to 2 loaded models and 1 parallel request; at most 3 attempts | 16, 49, 51 |
| a re-transcription uses audio other than the original recording | the new upload's SHA-256 must match the stored `source_sha256` | 33 |
| a caller acts with a campaign role it does not hold in RPG de Quinta | every request needs a delegation token signed with the RPG de Quinta private key, `aud: atdm-rag-api`, lifetime ≤ 60 s; user, campaign and role come only from its claims; the RAG holds only the public key | 53, 54 |
| a session's voice data outlives the deletion of its campaign in RPG de Quinta | RPG de Quinta calls `DELETE /api/v1/campaigns/{campaign_id}/audio-sessions` with a service token when it deletes a campaign; the RAG runs the S8 deletion for each session | 55 |
| an arbitrary class is loaded from configuration | `TRANSCRIPTION_ADAPTER` selects from a fixed registry; unknown names stop the worker at start-up | 47 |

## External behavior

| Behavior relied on | Verified by | Evidence |
| --- | --- | --- |
| pyannote diarization pipeline is gated: needs a Hugging Face access token and accepting the user conditions of the segmentation and diarization models | doc | https://huggingface.co/pyannote/speaker-diarization-3.1 — "you have to accept the conditions to access its files and content"; read 2026-12-15 |
| whisperX diarizes through pyannote (now `speaker-diarization-community-1`) and its diarization step needs an HF read token | doc | https://github.com/m-bain/whisperX README — `DiarizationPipeline(token=YOUR_HF_TOKEN, device=device)`; read 2026-12-15 |
| whisperX exposes no progress callback; progress is observable only at stage boundaries (transcribe, align, diarize) | doc | whisperX README Python example has no progress hook; read 2026-12-15. The plan reports progress per stage and keeps liveness in a lease, so it does not rely on intra-stage progress |
| pyannote and whisperX run on CPU and GPU | doc | pyannote model card — "run on CPU by default. You can send them to GPU"; read 2026-12-15 |
| NVIDIA device-plugin time-slicing lets several pods request `nvidia.com/gpu` on one physical GPU, with no memory or fault isolation | doc | https://github.com/NVIDIA/k8s-device-plugin — "each workload has access to the GPU memory and runs in the same fault-domain as of all the others (meaning if one workload crashes, they all do)"; read 2026-12-15 |
| Ollama unloads an idle model after 5 min by default, caps loaded models with `OLLAMA_MAX_LOADED_MODELS` "provided they fit in available memory", and can load a model split between CPU and GPU | doc | https://docs.ollama.com/faq — "By default models are kept in memory for 5 minutes before being unloaded"; "48%/52% CPU/GPU means the model was loaded partially onto both the GPU and into system memory"; read 2026-12-15 |
| whisperX lowers GPU memory with a smaller `batch_size` and `compute_type int8` | doc | https://github.com/m-bain/whisperX — "To reduce GPU memory requirements ... reduce batch size ... Use lighter compute type `--compute_type int8`"; read 2026-12-15 |
| RPG de Quinta models campaign roles as `GM` and `PLAYER`, numbers sessions per campaign, and deletes a campaign's members and sessions in cascade without notifying other systems | doc | `rpg_de_quinta/backend/prisma/schema.prisma` — `CampaignMember.role String @default("PLAYER") // "GM", "PLAYER"`, `campaign ... onDelete: Cascade`, `CampaignSession.sessionNumber Int`; read 2026-12-15 |
| RPG de Quinta signs its user tokens with a shared secret (HS256, `JWT_SECRET`, 15 min) — unusable by a second service without letting it mint app logins | doc | `rpg_de_quinta/backend/src/auth/auth.module.ts:69-70`, `jwt.strategy.ts:12`; read 2026-12-15 |
| the local cluster (kind, `kubernetes/kind-cluster.yaml`) exposes the NVIDIA GPU to pods with time-slicing | assumed | kind has no GPU configuration today and `kubernetes/base/ollama.yaml` requests no GPU. `blocks` Q7 (same spike) |
| whisperX `large-v3` fits the target GPU and a 7 h file does not exhaust host or GPU memory | assumed | README states only "<8GB gpu memory for large-v2 with beam_size=5"; nothing on large-v3 or long-audio memory. `blocks` Q7 |
| whisperX diarization keeps consistent `SPEAKER_XX` labels across a whole 7 h file processed in one call | assumed | not documented. `blocks` Q7 (same spike). Labels from separate calls or separate sessions are treated as not comparable (criterion 26) |
| Amazon S3 (production object store on AWS, chosen by the user over Ceph RGW once production moved to AWS) accepts a presigned PUT for one key until its expiry and refuses it for any other key and for a size other than the signed `Content-Length`, and supports HEAD, GET and DELETE; IAM limits each role to the two buckets | assumed | not yet run against the production account. `blocks go-live` Q12 (same contract suite as criterion 52). The plan does not rely on S3 lifecycle rules: expiry is an application sweeper (criterion 22) |
| SeaweedFS S3 gateway (development and test object store, `chrislusf/seaweedfs:4.58`, one `weed server -s3` pod on kind): presigned PUT works for its key until expiry and is refused for another key and after expiry; HEAD, GET, DELETE (idempotent) and `LastModified` work; keys are limited to their buckets; a 2 GiB presigned PUT is stored intact; a signed `Content-Length` is enforced | sandbox | 2026-12-15, checks C1–C10 pass and C11 refuses a 2 MiB PUT on a 1 MiB URL; peak memory 770 MiB — [spikes/q10/results.md](spikes/q10/results.md) |

## Shape

Reuses the token-ingestion pipeline from normalization to persistence, the Redis job
stream, `IngestionJob`, `EmbeddingGeneration` and the generation switch; adds a
transcription worker, an audio parser, a speaker mapper, a time-range source location and
an object-storage port. The rules that change an outcome — upload ownership, consent,
lease and attempts, speaker resolution, chunk boundaries and keys, visibility and entity
provenance filters, session filters, deletion — run in the application layers of
`rag-api`, `rag-transcription` and `rag-ingestion`, behind ports, where unit tests reach
them without Whisper, the object store, Redis or Neo4j.

1. DM calls POST /api/v1/audio-uploads (door 1) -> `rag-api` (exists) authorizes the DM of `campaign_id`, records `upload_id` with campaign and uploader, returns a presigned PUT for `raw-audio/<campaign_id>/<upload_id>` through `ObjectStoragePort` (door 10); the client uploads directly
2. DM calls `POST /api/v1/audio-sessions` (door 1) -> `rag-api` (exists) checks the `upload_id` belongs to this DM and campaign and is unused, checks consent, stats the object (exists, ≤ 2 GB) without reading it, applies idempotency, persists `AudioSession` (`visibility: dm_only` by default) and `IngestionJob` (`queued`), publishes `audio.transcribe`
3. `rag-transcription` (door 2) takes the job's PostgreSQL lease (new epoch, attempt counted) and acknowledges the Redis entry; a duplicate delivery for a job with a valid lease is acknowledged and dropped; the reaper republishes jobs whose lease expired
4. `rag-transcription` (door 2) downloads the object and verifies `source_sha256`; on mismatch the job ends `failed` `source_checksum_mismatch`
5. `TranscriptionPort` (door 3) -> `WhisperXTranscriptionAdapter` (new) runs `asr`, `align`, `diarize` on the whole file in a child process with a timeout; each stage result is written under its epoch and promoted by an epoch-checked PostgreSQL row, so a retry resumes after the last promoted stage; the parent renews the lease every 60 s and kills the child if renewal fails or the session is `deleting`
6. `rag-transcription` (door 2) persists the raw-label segments file and a `TranscriptGeneration` row (door 4), then deletes the raw audio (door 5); `IngestionJob.stage` becomes `transcribed` and it publishes `document.ingest` with `source_type: "audio_session"`, keyed by transcript generation, mapping version and chunk strategy (door 7)
7. `rag-ingestion` (exists) -> `AudioParser` (new) turns segments into turns with `TimeRangeLocation` (door 6); `SpeakerMapper` (new) applies the mapping of that transcript generation and prefixes each turn `"<speaker>: "`; unmapped labels stay `SPEAKER_XX`
8. `TextNormalizer` (new — delivered by token-ingestion) keeps turn boundaries and timestamps
9. `SemanticChunker` (new — delivered by token-ingestion) applies 400–600 / 800 / 80, preferring turn boundaries, and lists each chunk's speakers (door 7)
10. `ChunkMetadataBuilder` (new — delivered by token-ingestion) adds `campaign_id`, `session_number`, `speakers`, `visibility`, `transcript_generation_id`, `document_type: "audio_session"`
11. `EntityLinker` (new — delivered by token-ingestion) links entities and records source chunk ids on each entity and relation it creates or touches (door 8)
12. `EmbeddingGenerator`, `Neo4jWriter`, `PostgresWriter` (new — delivered by token-ingestion) embed and write the generation; the switch refuses if the session is `deleting`
13. out: `IngestionJob` `completed`; the Retrieval Service (new — question plan) filters campaign, visibility, session and entity provenance inside the Neo4j query; the Citation Builder formats `[Sessão N · HH:MM:SS–HH:MM:SS]`

```mermaid
flowchart LR
    API["rag-api (exists)"] -->|1. presigned PUT| OS["ObjectStoragePort (door 10)"]
    API -->|2. audio.transcribe| Q["Redis Streams (exists)"]
    Q -->|3. lease + ack| TW["rag-transcription (door 2)"]
    TW -->|4. download + sha256| OS
    TW -->|5. asr / align / diarize| TP["TranscriptionPort (door 3) → WhisperXTranscriptionAdapter (new)"]
    TW -->|6. segments + row| ST["TranscriptGeneration (door 4)"]
    TW -->|6. delete raw audio| RA["raw-audio lifecycle (door 5)"]
    TW -->|6. document.ingest| Q
    Q -->|7. claim| ING["rag-ingestion (exists) → AudioParser (new) → SpeakerMapper (new)"]
    ING -->|8-12. normalize, chunk, metadata, link, embed, write| PIPE["token-ingestion pipeline (new — delivered by token-ingestion)"]
    PIPE -->|13. filtered retrieval| RET["Retrieval Service (new — question plan)"]
```

**Changes underneath**

| Front | What changes |
| --- | --- |
| domain | `SourceLocation` meant a page range; now it is `PageRangeLocation` or `TimeRangeLocation` — the token-ingestion `ChunkMetadataBuilder` and Citation Builder branch on it |
| domain | `Chunk` gains `speakers` (ordered list) and `session_number`; document chunks leave both empty |
| domain | `IngestionJob` keeps the token-ingestion `status` machine and gains `stage`, `lease_owner`, `lease_epoch`, `lease_expires_at` and per-stage `attempts`; `stage` never changes `status` by itself |
| domain | `Entity` and graph relations gain `source_chunk_ids`; reachability for a caller is decided by those sources |
| stored data | new tables `audio_uploads`, `audio_sessions`, `transcript_generations`, `speaker_mapping_entries`, `audio_session_audit`; new buckets `raw-audio` and `transcripts`; nothing to backfill (no data exists) |
| readers | Retrieval Service and Citation Builder read `TimeRangeLocation`, `session_number`, `visibility`, `source_chunk_ids`; `GET /api/v1/jobs/{job_id}` shows the new stages |
| shared code | token-ingestion criterion 5 (`source_sha256` + strategy returns the existing job) and the chunk key `document_hash + chunk_index + chunk_strategy` (`docs/ingestion.md:57`) — for `audio_session` the hash part is `transcript_generation_id + mapping_version` and chunk ids include `chunk_generation_id`; the token-ingestion plan must state this variant before its build |
| shared code | `EntityLinker` (token-ingestion door 3) — records provenance; C4 "filtros finais de visibilidade" (`docs/c4-architecture.md:251`) becomes an in-query filter for the graph path; both documents are updated with this plan |
| infrastructure | no object store is deployed today (`kubernetes/base` has none); token ingestion's S0 adds SeaweedFS (one `weed server -s3` pod) with the audio buckets to the local development and test cluster (delivered by token-ingestion, its criterion 2), and production on AWS uses Amazon S3 through the existing Terraform module `infrastructure/modules/object-storage`; both get the two buckets, and `rag-api`, `rag-transcription` and the sweeper get credentials (SeaweedFS identities locally, IAM roles on AWS) limited to them; the sweeper and reaper run as scheduled tasks |
| infrastructure | `kubernetes/base/ollama.yaml` requests no GPU today; S10 makes `ollama` and `rag-transcription` each request `nvidia.com/gpu: 1` on a time-sliced GPU (2 replicas) and sets Ollama's loaded-model and parallel limits — question latency rises while a transcription runs |

```mermaid
erDiagram
    Campaign ||--o{ AudioUpload : "authorizes"
    AudioUpload ||--o| AudioSession : "used by"
    Campaign ||--o{ AudioSession : "contains"
    AudioSession ||--o{ TranscriptGeneration : "produces"
    TranscriptGeneration ||--o{ SpeakerMappingEntry : "label to name"
    AudioSession ||--o{ IngestionJob : "processed by"
    TranscriptGeneration ||--o{ Chunk : "source of"
    Chunk }o--|| EmbeddingGeneration : "belongs to"
    Chunk ||--|| TimeRangeLocation : "located at"
    Chunk }o--o{ Entity : "mentions (provenance)"
    AudioSession ||--o{ AudioSessionAudit : "audited by"
```

New: `AudioUpload`, `AudioSession`, `TranscriptGeneration`, `SpeakerMappingEntry`,
`TimeRangeLocation`, `AudioSessionAudit`, entity provenance. One-way constraints:
`upload_id` used by at most one session; `(campaign_id, session_number)` unique and
`(campaign_id, source_sha256)` unique (door 1); one active `TranscriptGeneration` and one
active chunk generation per session (doors 4, 7); `SpeakerMappingEntry` unique per
`(transcript_generation_id, label)`; at most one valid lease per job (door 2).

```mermaid
stateDiagram-v2
    [*] --> queued : POST audio-sessions
    queued --> asr : lease taken
    asr --> align : asr promoted
    align --> diarize : align promoted
    diarize --> transcribed : TranscriptGeneration persisted, audio deleted
    transcribed --> chunking : document.ingest claimed
    chunking --> embedding
    embedding --> writing
    writing --> completed : generation switched
    asr --> asr : lease expired, reaper republishes
    asr --> failed : attempts exhausted / checksum mismatch / source expired
    align --> failed : attempts exhausted
    diarize --> failed : attempts exhausted
    asr --> waiting_gpu : free VRAM below requirement
    align --> waiting_gpu : free VRAM below requirement
    diarize --> waiting_gpu : free VRAM below requirement
    waiting_gpu --> asr : VRAM free, next stage resumes
    waiting_gpu --> cancelled : session deleting
    embedding --> failed : attempts exhausted
    queued --> cancelled : session deleting
    asr --> cancelled : session deleting
    align --> cancelled : session deleting
    diarize --> cancelled : session deleting
    transcribed --> cancelled : session deleting
    chunking --> cancelled : session deleting
    embedding --> cancelled : session deleting
    writing --> cancelled : session deleting
    completed --> [*]
    failed --> [*]
    cancelled --> [*]
```

## Surface

| Route | In | Out | Status | Who |
| --- | --- | --- | --- | --- |
| `POST /api/v1/audio-uploads` | `campaign_id`, `size_bytes` | `upload_id`, `upload_url` (presigned PUT, 60 min), `expires_at` | `201`, `401`, `403`, `413`, `422` | DM of the campaign; others `403`, anonymous `401` |
| `POST /api/v1/audio-sessions` | `campaign_id`, `session_number`, `upload_id`, `source_sha256`, `consent_confirmed`, `consenting_member_ids`, optional `visibility` (`dm_only` default, `campaign`), optional `speaker_mapping` `{SPEAKER_XX: name}`, optional `language` (default `pt`) | `session_id`, `job_id` | `202` new, `200` same request repeated, `400`, `401`, `403`, `409` `session_number_taken` / `audio_already_ingested`, `413`, `422` `upload_not_owned` / `source_not_found` / `consent_required` | DM of the campaign; others `403`, anonymous `401` |
| `GET /api/v1/audio-sessions/{id}` | session id | metadata, visibility, consent record, transcript generation status, mapping of the active transcript generation with its unmapped labels | `200`, `401`, `404` | DM of the campaign; anyone else, and everyone once `deleting`, `404` |
| `PATCH /api/v1/audio-sessions/{id}` | `visibility` | session metadata | `200`, `401`, `404`, `422` | DM of the campaign; anyone else `404` |
| `PATCH /api/v1/audio-sessions/{id}/speakers` | `speaker_mapping` patch `{SPEAKER_XX: name}` for the active transcript generation | `job_id` of the regeneration job | `202`, `401`, `404`, `409` `job_in_progress`, `422` `unknown_label` | DM of the campaign; anyone else `404` |
| `POST /api/v1/audio-sessions/{id}/retranscribe` | `upload_id` of a fresh upload, `source_sha256`, optional `model` from the allowed list | `job_id` | `202`, `401`, `404`, `409` `job_in_progress`, `422` `source_mismatch` / `upload_not_owned` / `model_not_allowed` | DM of the campaign; anyone else `404` |
| `DELETE /api/v1/audio-sessions/{id}` | session id | `job_id` of the deletion job | `202`, `401`, `404` | DM of the campaign; anyone else `404` |
| `GET /api/v1/jobs/{job_id}` | job id | `status`, `stage`, `progress` (0–100 by stage), attempts, counters, `lease_expires_at` | `200`, `401`, `404` | creator of the job or DM of its campaign; anyone else `404` |
| `DELETE /api/v1/campaigns/{campaign_id}/audio-sessions` | campaign id | `job_id` of the deletion job | `202`, `401`, `403` | RPG de Quinta backend with a service token (`campaign_role: SERVICE`); user tokens `403` |
| `POST /api/v1/questions` | `question`, optional `campaign_id`, optional `session_number`, optional `session_range: {from, to}` | answer with citations | `200`, `400`, `401`, `403`, `422` `campaign_required` / `invalid_session_range` | members of the campaign when `campaign_id` is sent (players see only `campaign` visibility and entities reachable through it); anyone authenticated for corpus-only questions |

## Landing

| One-way door | Literal shape | Alternative rejected |
| --- | --- | --- |
| 1. upload and session contract | `POST /api/v1/audio-uploads` returns a single-use `upload_id` bound to campaign and uploader and a presigned PUT for `raw-audio/<campaign_id>/<upload_id>`; `POST /api/v1/audio-sessions` takes that `upload_id`; uniqueness `(campaign_id, session_number)`, `(campaign_id, source_sha256)`, `upload_id` used once; the API only stats the object | a free `source_key` — any DM can ingest another campaign's upload; multipart through the API — 2 GB bodies on the API; hashing in the API — blocks the caller for minutes; bucket credentials in clients — read and delete access to every recording |
| 2. transcription worker and lease | `rag-transcription` consumes `audio.transcribe`; liveness is the PostgreSQL lease delivered by token-ingestion S0 (its door 8, criterion 3), here with per-stage attempts and fields (`lease_owner`, `lease_epoch`, `lease_expires_at` = now + 5 min, renewed every 60 s); the Redis entry is acknowledged once the lease is taken; a reaper every 5 min republishes non-terminal jobs whose lease expired; every write is conditional on `lease_epoch` | Redis claim idle time as heartbeat plus a PostgreSQL lock — two sources of truth that disagree when one is down; transcription inside `rag-ingestion` — a multi-hour job blocks document ingestion |
| 3. transcription port | `transcribe(source_path, config, on_stage: Callable[[str, int], None], checkpoint: CheckpointStore) -> list[Segment]`, run in a child process with a timeout of 20 × audio duration per stage; adapters from a registry `{"whisperx": WhisperXTranscriptionAdapter, "mock": MockTranscriptionAdapter}` | a progress percentage inside a stage — whisperX does not expose one; in-process stages — an OOM kill takes the lease holder down and skips the attempt count; a class name from env — arbitrary code path |
| 4. transcript kept as a generation | raw-label segments JSON at `transcripts/<session_id>/<generation_id>.json`, row in `transcript_generations` with model, version, language; speaker mapping entries belong to one transcript generation; deleted only by session deletion | campaign-wide label mapping — pyannote numbers speakers per call, so `SPEAKER_00` is not the same person across sessions or re-transcriptions; discarding the transcript — any re-chunk or embedding change would need hours of re-transcription |
| 5. raw audio lifecycle | explicit delete right after door 4 succeeds; a daily sweeper deletes raw objects older than 14 days without a valid lease and unregistered uploads older than 24 h; a job that finds its source gone ends `failed` `source_expired` | store lifecycle rules — unverified for the store that will be deployed and enforced late by a scanner; 24 h expiry — shorter than a CPU run plus backlog; keeping audio forever — 0.5–2 GB per session |
| 6. time-range source location | `TimeRangeLocation{start_seconds: float, end_seconds: float}` as a variant of `SourceLocation` | reusing `page_start`/`page_end` — pages do not exist in audio and the mapping is lossy |
| 7. audio chunk identity | `Chunk.speakers: list[str]` in first-appearance order, turn text prefixed `"<speaker>: "`; audio `document.ingest` key `(transcript_generation_id, mapping_version, chunk_strategy)`; chunk id `hash(session_id, chunk_generation_id, chunk_index)`; unchanged chunk texts copy vectors into the new generation | one `speaker` per chunk — chunks span several turns; reusing the document key — a patch keeps the same audio hash and strategy and would be deduplicated or overwrite the active chunks |
| 8. entity provenance | every `Entity` and relation written from a chunk carries `source_chunk_ids`; retrieval reaches it only through a source the caller may see; deleting a session removes its ids and drops entities left with none | visibility only on chunks — graph expansion leaks DM-only NPCs and relations; filtering after the merge — the context already holds the leaked node |
| 9. session deletion | `DELETE` sets `audio_sessions.state = deleting` in one transaction with an audit row; promotions, publishes and generation switches check it in their own transaction; the purge runs once no valid lease remains | deleting rows while workers run — a running stage re-creates the transcript and chunks afterwards |
| 10. object storage port | `ObjectStoragePort` (delivered by token-ingestion S0, its criterion 2) with `presign_put(key, ttl)`, `stat(key)`, `get(key)`, `put(key)`, `delete(key)`, `list(prefix, older_than)`; one adapter, `S3ObjectStorageAdapter`, speaking the S3 API, pointed by configuration at SeaweedFS in development and tests and at Amazon S3 in production on AWS; one contract suite proves both stores | binding the code to the MinIO client — its community edition is archived and unmaintained; Ceph in development — heavy for a single-node kind cluster; Garage or Ceph RGW — user chose SeaweedFS for development and, with production on AWS, Amazon S3 |

| 11. delegation token from RPG de Quinta | JWT signed with EdDSA (Ed25519) by the RPG de Quinta backend: `iss: rpg-de-quinta`, `aud: atdm-rag-api`, `sub` (RPG de Quinta user id), `campaign_id`, `campaign_role` (`GM`, `PLAYER` or `SERVICE`), `campaign_member_ids`, `campaign_system_code` (added by question-answering door 3), `iat`, `exp` ≤ `iat` + 60 s, `jti`; the RAG holds only the public key; only the RPG de Quinta backend calls the RAG API (clients call RPG de Quinta, which calls the RAG; uploads go straight to the store through the presigned URL) | sharing `JWT_SECRET` (HS256) — the RAG could mint RPG de Quinta logins; a user and membership store in the RAG, or Keycloak — duplicates accounts and memberships that RPG de Quinta already owns and lets them drift |

- Nothing else in this change is hard to reverse

## Criteria

### S1: Upload is scoped, accepted, deduplicated and enqueued (P1)

A DM uploads a recording for their campaign and gets a job without waiting for it.

**Acceptance Criteria**

1. WHEN the DM of a campaign calls `POST /api/v1/audio-uploads` THEN the system SHALL record an `upload_id` bound to that campaign and DM and SHALL return `201` with a presigned PUT for `raw-audio/<campaign_id>/<upload_id>` that expires in 60 min and signs `Content-Length` equal to the declared `size_bytes`, so the store refuses an upload of any other size.
2. IF the caller is not the DM of `campaign_id` THEN `POST /api/v1/audio-uploads` and `POST /api/v1/audio-sessions` SHALL return `403` and SHALL write nothing.
3. WHEN the DM posts a valid session for an uploaded object of their own `upload_id` THEN the system SHALL persist `AudioSession` with `visibility: dm_only` unless `campaign` is sent, persist an `IngestionJob` with `status: queued`, publish one `audio.transcribe` entry and return `202` with `session_id` and `job_id`.
4. WHEN the same `campaign_id`, `session_number` and `source_sha256` are posted again THEN the system SHALL return `200` with the existing `session_id` and `job_id` and SHALL create no record and no Redis entry.
5. IF `session_number` already exists in the campaign with another `source_sha256` THEN the system SHALL return `409` `session_number_taken`; IF the `source_sha256` already exists in the campaign under another `session_number` THEN it SHALL return `409` `audio_already_ingested`.
   - session 3 with sha A, then session 3 with sha B → 409 `session_number_taken`; session 4 with sha A → 409 `audio_already_ingested`; session 3 with sha A in another campaign → 202
6. IF the `upload_id` was issued for another campaign or another user, or is already used by a session THEN the system SHALL return `422` `upload_not_owned` and SHALL write nothing.
   - DM of campaign A posts the `upload_id` issued to the DM of campaign B → 422, and B's object is untouched
7. IF `consent_confirmed` is not `true`, or `consenting_member_ids` is empty or holds a user absent from the token's `campaign_member_ids` THEN the system SHALL return `422` `consent_required` and SHALL write nothing; otherwise it SHALL store the consent with the DM and the timestamp.
8. IF the object of the `upload_id` does not exist THEN the system SHALL return `422` `source_not_found`; IF it is larger than 2 GB THEN `413` before any database write.
   - 2 147 483 648 bytes → accepted; 2 147 483 649 bytes → 413

**Independent test:** issue an upload as DM of A, post the session twice, and confirm one
`AudioSession`, one `IngestionJob` and one Redis entry; post B's `upload_id` as DM of A
and confirm `422` with no rows.

### S2: Transcription is leased, resumable and bounded (P1)

The worker turns the recording into speaker-attributed segments, survives crashes, and never runs a job twice or forever.

The lease, reaper and attempt cap come from token-ingestion S0 (its criterion 3); criteria 12–16 hold them for the transcription stages, and this slice adds the stage checkpoints.

**Acceptance Criteria**

9. WHEN `rag-transcription` processes a job THEN the system SHALL produce segments with `start_seconds`, `end_seconds`, `text` and raw `speaker` label for every detected turn, ordered by `start_seconds`.
10. IF the downloaded object's SHA-256 differs from `source_sha256` THEN the system SHALL end the job `failed` with `source_checksum_mismatch` and SHALL run no transcription stage.
11. WHEN a stage starts or ends THEN the system SHALL update `IngestionJob.stage` and `progress` (`asr` 0–60, `align` 60–75, `diarize` 75–95, `transcribed` 100) and SHALL log a stage event with `job_id`, `session_id`, stage, attempt, duration and outcome.
12. WHILE a stage runs the worker SHALL renew the lease every 60 s, and IF it cannot renew before `lease_expires_at` THEN it SHALL kill the stage process and SHALL write nothing further.
13. IF a write (stage promotion, `TranscriptGeneration`, stage or status change) carries a `lease_epoch` lower than the job's current epoch THEN PostgreSQL SHALL reject it and the object written under that epoch SHALL not be promoted.
    - worker A loses its lease, worker B takes epoch 2 and promotes `asr`; A then tries to promote `asr` with epoch 1 → rejected, B's checkpoint stands
14. WHEN a job is non-terminal and its lease has expired THEN the reaper SHALL republish it once per run, and WHEN a worker receives an entry for a job whose lease is valid THEN it SHALL acknowledge the entry and run no stage.
15. IF a worker dies after `asr` is promoted THEN the next attempt SHALL resume at `align` and SHALL not run `asr` again.
16. WHEN a worker takes the lease for a stage THEN the system SHALL increment that stage's `attempts` in PostgreSQL, and IF `attempts` would exceed 3 THEN it SHALL end the job `failed` `stage_attempts_exhausted` without running the stage.
    - the child process is OOM-killed three times in `diarize` → third kill leaves attempts 3; the reaper's republish → failed, no fourth run
17. IF a stage runs longer than 20 × the audio duration THEN the worker SHALL kill it and count the attempt.
18. IF the source object is missing when a stage needs it THEN the system SHALL end the job `failed` `source_expired`; WHEN a job is retried at or after `transcribed` THEN it SHALL not download or need the audio.

**Independent test:** with `MockTranscriptionAdapter`, kill the child after `asr` is
promoted and confirm the next attempt starts at `align`; run two workers on one job and
confirm one runs and the other acknowledges and stops; kill the child three times and
confirm `failed` `stage_attempts_exhausted`.

### S3: Transcript kept, raw audio deleted (P1)

The transcript is permanent; the recording is removed as soon as it is no longer needed.

**Acceptance Criteria**

19. WHEN the segments file and the `TranscriptGeneration` row are both persisted THEN the system SHALL delete the raw audio object and SHALL record `audio_deleted_at`.
20. IF persisting the segments file or the row fails THEN the system SHALL not delete the raw audio.
21. IF the explicit delete fails THEN the job SHALL continue to `transcribed` and SHALL record a `raw_audio_delete_failed` warning.
22. WHEN the daily sweeper runs THEN it SHALL delete raw objects older than 14 days whose job holds no valid lease and uploads never registered older than 24 h, and SHALL delete nothing else.
    - 15-day-old object, job `failed` → deleted; 15-day-old object with a valid lease → kept; 2-hour-old unregistered upload → kept

**Independent test:** inject a failure on the transcript write and confirm the raw audio
still exists; inject a failure on the delete and confirm the job reaches `completed` with
one warning; run the sweeper over the three example objects.

### S4: Speakers are named per transcript (P1)

Every chunk names its speakers when the DM mapped them for that transcript.

**Acceptance Criteria**

23. WHEN a label has a mapping entry for the active transcript generation THEN every turn of that label SHALL carry the mapped name.
24. IF a label has no mapping entry THEN its turns SHALL keep the label (e.g. `SPEAKER_02`) and SHALL not be discarded.
25. WHEN a chunk is built THEN its `speakers` SHALL list, in first-appearance order and without repetition, the names of the turns it contains, and its text SHALL prefix each turn with `"<speaker>: "`.
26. WHEN a new transcript generation becomes active THEN its mapping SHALL start empty, no mapping of another generation or session SHALL apply to it, and `GET /api/v1/audio-sessions/{id}` SHALL list its labels as unmapped.

**Independent test:** ingest a fixture with `SPEAKER_00 → "Mestre"` sent at upload and
`SPEAKER_02` unmapped; confirm `speakers` and turn prefixes on every chunk; re-transcribe
and confirm the new generation shows both labels unmapped.

### S5: Audio chunks flow through the shared pipeline (P1)

Audio chunks reach retrieval through the same embedding and write path as documents.

**Acceptance Criteria**

27. WHEN `SemanticChunker` processes audio turns THEN it SHALL emit chunks of 400–600 tokens except the last, never above 800, with 80-token overlap, closing at a turn boundary when one falls inside the 400–600 window and otherwise at a sentence boundary.
    - turns of 120 tokens each → each chunk closes after a whole turn; one turn of 1 500 tokens → split at sentences into chunks ≤ 800
28. WHEN a chunk is written THEN it SHALL carry a `TimeRangeLocation` from the first turn's start to the last turn's end, plus `campaign_id`, `session_number`, `visibility` and `transcript_generation_id`.
29. WHEN the same transcript generation and mapping version are ingested twice with the same chunk strategy THEN the system SHALL produce identical ordered chunks, token counts and time ranges and SHALL create no duplicate chunk ids.
30. WHEN the mapping version or the transcript generation changes THEN the audio `document.ingest` key SHALL differ and the new chunks SHALL get ids of a new chunk generation, leaving every active chunk untouched until the switch.
    - same transcript, mapping v1 → v2 → new job and new chunk ids; same transcript, mapping v1 replayed → existing job returned

**Independent test:** ingest a 10-minute transcript fixture twice and compare chunks;
bump the mapping version and confirm a new chunk generation while the active ids are unchanged.

### S6: Speaker correction and re-transcription without losing the working set (P2)

A DM corrects a speaker name or re-transcribes, and the change reaches text and embeddings safely.

**Acceptance Criteria**

31. WHEN the DM patches a session's speakers THEN the system SHALL return `202` with a `job_id`, build a new chunk generation, re-embed only chunks whose text changed, copy vectors of unchanged chunks, and switch the session to the new generation atomically.
32. WHEN the regeneration completes THEN no active chunk of the session SHALL list the old label in `speakers` or contain `"<old label>: "` in its text.
33. IF a re-transcription is requested with an upload whose `source_sha256` differs from the session's original THEN the system SHALL return `422` `source_mismatch` and SHALL create no job.
34. IF a regeneration or re-transcription job fails THEN the previous generation SHALL remain active and retrievable, unchanged.
35. IF a patch or re-transcription arrives while a job of the same session is not terminal THEN the system SHALL return `409` `job_in_progress`.
36. WHEN a re-transcription completes THEN the system SHALL keep the previous `TranscriptGeneration` and SHALL make the new one active.

**Independent test:** patch `SPEAKER_02 → "Rael"` with an injected embedding failure and
confirm the old generation still answers; patch again without the failure and confirm
`speakers` and text show `Rael` and the unchanged chunks kept their vectors.

### S7: Retrieval scoped by campaign, session, visibility and provenance (P1)

Questions return session content, directly or through the graph, only to people allowed to see it.

**Acceptance Criteria**

37. WHEN a question is asked with a `campaign_id` THEN the system SHALL retrieve only chunks of that campaign the caller may see, filtering `visibility` inside the Neo4j query, and SHALL cite session chunks as `[Sessão N · HH:MM:SS–HH:MM:SS]`.
38. IF the caller is a player of the campaign THEN chunks of `dm_only` sessions SHALL never reach the retrieved context; IF the caller is not a member THEN the system SHALL return `403`.
39. WHEN graph expansion or entity vector search runs for a caller THEN it SHALL reach an entity or relation only if at least one of its `source_chunk_ids` is a chunk the caller may see.
    - NPC mentioned only in a `dm_only` session → unreachable for a player, reachable for the DM; the same NPC also mentioned in a `campaign` session → reachable for the player
40. WHEN `session_number` is sent THEN the system SHALL restrict retrieval to that session; WHEN `session_range: {from, to}` is sent THEN it SHALL restrict to sessions `from`..`to` inclusive.
    - `{from: 2, to: 5}` → sessions 2, 3, 4, 5; `{from: 5, to: 2}` → 422 `invalid_session_range`
41. IF `session_number` or `session_range` is sent without `campaign_id` THEN the system SHALL return `422` `campaign_required`; a question without any of the three SHALL search only the corpus that has no campaign.
42. WHEN the DM changes a session's `visibility` THEN the system SHALL update every active chunk of the session in one Neo4j transaction and the next question SHALL apply the new value to chunks and to entity reachability.

**Independent test:** ingest sessions 1–3 of campaign A (session 2 `dm_only`, naming an
NPC no other session names) and session 1 of campaign B; as a player of A with
`session_range {1,3}`, confirm only sessions 1 and 3 appear and the NPC is unreachable;
as the DM, confirm both appear; switch session 2 to `campaign` and confirm the player now
reaches it.

### S8: Session deletion, including mid-job (P2)

A DM removes a session and everything derived from it, even while it is being processed.

**Acceptance Criteria**

43. WHEN the DM deletes a session THEN the system SHALL, in one transaction, set the session to `deleting` (and its Neo4j `Source.state` to `deleting` before returning, so question candidates drop it at once — question-answering criterion 9), write an audit row with `session_id`, who and when, and request cancellation of any non-terminal job; from that moment `GET /api/v1/audio-sessions/{id}` SHALL return `404` and questions SHALL exclude the session's chunks.
44. WHILE a session is `deleting` the system SHALL refuse every stage promotion, `TranscriptGeneration` write, `document.ingest` publish and generation switch for it, and a running worker SHALL kill its stage within one lease renewal (60 s) and end the job `cancelled`.
    - worker in `diarize` when delete arrives → stage killed, no transcript promoted; `rag-ingestion` in `writing` → generation switch refused
45. WHEN no valid lease remains on the session's jobs THEN the purge SHALL remove the raw audio, transcript files and checkpoints of every epoch, every chunk generation and vector of the session, the session's ids from entity provenance, entities left with no source, the mapping entries, and every stored question citing the session (question-answering criterion 31), keeping only the audit row.

**Independent test:** delete a session while a mock stage is running and while a mock
writer is about to switch; confirm the stage is killed, nothing is promoted or switched,
and afterwards no chunk, transcript object, entity sourced only from it or session row
remains, while the audit row exists.

### S9: Transcription adapter is swappable (P2)

Changing the transcription provider touches only the adapter and the registry.

**Acceptance Criteria**

46. WHEN `rag-transcription` application tests run THEN they SHALL use `MockTranscriptionAdapter` and the domain and application packages SHALL import no adapter module.
47. IF `TRANSCRIPTION_ADAPTER` names an entry not in the registry THEN the worker SHALL refuse to start with a configuration error naming the allowed values.
48. WHEN `WHISPER_MODEL` changes to a value in the allowed model list THEN the next job SHALL record it on its `TranscriptGeneration` without a code change, and IF the value is not in the list THEN the worker SHALL refuse to start.

**Independent test:** static import check on domain and application packages; start the
worker with `TRANSCRIPTION_ADAPTER=unknown` and confirm it exits with the error.

### S10: Transcription shares the GPU with Ollama (P1)

Transcription and question answering run on one GPU without one crashing the other.

**Acceptance Criteria**

49. WHEN a GPU stage is about to start THEN the worker SHALL read free GPU memory through NVML, and IF it is below that stage's configured requirement THEN it SHALL set the stage to `waiting_gpu`, release the lease without counting an attempt, and try again after 5 min.
    - requirement 6 GB, free 4 GB → `waiting_gpu`, attempts unchanged; free 7 GB → stage starts and attempts +1
50. WHILE a job is `waiting_gpu` `GET /api/v1/jobs/{job_id}` SHALL return stage `waiting_gpu` with `waiting_since`, and the job SHALL not move to `failed` for waiting.
51. The Kubernetes manifests SHALL request `nvidia.com/gpu: 1` for `ollama` and `rag-transcription` on a device plugin with time-slicing of 2 replicas, set `OLLAMA_MAX_LOADED_MODELS=2` and `OLLAMA_NUM_PARALLEL=1`, and run `rag-transcription` with `compute_type int8` and the batch size and stage requirements recorded by the Q7 spike.

56. WHILE the clock (America/Sao_Paulo) is outside `TRANSCRIPTION_WINDOW` (default `02:00-08:00` in the local environment, empty = always) the worker SHALL start no new GPU stage, leaving the job `queued` or at its last promoted stage without counting an attempt; a stage already running SHALL finish.
    - upload at 15:00 → `asr` starts at 02:00; `asr` ends at 07:50 → `align` starts at 07:50; `align` ends at 08:10 → `diarize` waits until 02:00; window empty → starts at once

**Independent test:** with a fake NVML reporting 4 GB free and a 6 GB requirement, confirm
`waiting_gpu`, unchanged attempts and a retry after 5 min; report 7 GB and confirm the
stage starts; a `kustomize build` assertion checks the GPU requests and Ollama limits.

### S11: One object storage contract for SeaweedFS and Amazon S3 (P1)

The same adapter behaves the same against the development store and the production store.

The SeaweedFS half of criterion 52 is delivered by token-ingestion S0 (its criterion 2); this slice keeps it in the build and adds the Amazon S3 run (Q12).

**Acceptance Criteria**

52. The `ObjectStoragePort` contract suite SHALL pass against SeaweedFS in the development and test environment and against Amazon S3 in the production account before go-live: a presigned PUT succeeds for its key before expiry, is refused for another key and after expiry; HEAD returns size without the body; GET returns the uploaded bytes; DELETE removes the object and a second DELETE succeeds; `list(prefix, older_than)` returns only older objects under the prefix; a PUT whose size differs from the signed `Content-Length` is refused.
    - PUT with the URL for `raw-audio/A/u1` to `raw-audio/A/u2` → refused; PUT 61 min after a 60 min URL → refused

**Independent test:** run the contract suite with the endpoint of each store in configuration; the build fails if either run fails.

### S12: Identity delegated by RPG de Quinta (P1)

The RAG trusts who the caller is and what role they hold only from a short-lived token RPG de Quinta signs.

**Acceptance Criteria**

53. WHEN a request carries a token signed by the configured RPG de Quinta public key, with `iss: rpg-de-quinta`, `aud: atdm-rag-api`, unexpired and with `exp` − `iat` ≤ 60 s THEN the system SHALL take the user, `campaign_id`, `campaign_role` and `campaign_member_ids` only from its claims.
    - signed by another key → 401; expired → 401; `aud: rpg-de-quinta` → 401; lifetime 300 s → 401; no token → 401
54. IF the token's `campaign_id` differs from the campaign of the resource or of the request body THEN the system SHALL answer as if the resource did not exist (`404` on session routes, `403` on campaign-scoped creation and questions).
    - GM token of campaign A on a session of campaign B → 404; GM token of A posting `campaign_id` B → 403
55. WHEN the RPG de Quinta backend calls `DELETE /api/v1/campaigns/{campaign_id}/audio-sessions` with a `SERVICE` token for that campaign THEN the system SHALL run the S8 deletion for every session of the campaign; IF the token is a user token THEN it SHALL return `403`.

Criterion 53 is delivered by [token ingestion](../token-ingestion/plan.md) criterion 1, which builds the verifier first and on which [question-answering](../question-answering/plan.md) criterion 2 relies; this slice adds 54 and 55 on top.

**Independent test:** sign tokens with a test key and with a foreign key; confirm each
example status; delete a campaign with two sessions through the service route and confirm
both are purged.

## Build order

1. Q10 spike: SeaweedFS on kind — done 2026-12-15, C1–C10 pass ([spikes/q10/results.md](spikes/q10/results.md)). Q7 spike: whisperX and Ollama on the shared GPU — pending.
2. Dependency: token ingestion, whose S0 delivers the verifier, SeaweedFS and the lease. Identity comes from RPG de Quinta; until its side exists (Q14), S12 runs on a test signing key.
3. S12 → S1 → S2 → S3 → S4 → S5 → S11 (thin end-to-end path on SeaweedFS, contract suite in the build).
4. S6, S8, S9, S10.
5. S7, once `POST /api/v1/questions` exists (Q9).
6. RPG de Quinta side of the integration (Q14) wired and tested against the RAG.
7. Last step, before go-live: Q12, the criterion 52 contract suite against Amazon S3 in the production AWS account, with the IAM roles of `rag-api`, `rag-transcription` and the sweeper. Go-live waits for it.

## Out of scope

| Excluded | Why |
| --- | --- |
| Real-time or streaming transcription | sessions are recorded files |
| GPU partitioning with MPS or MIG | time-slicing is enough for one node; MPS/MIG need hardware and driver setup beyond this plan |
| Recognizing the same player's voice across sessions | needs a voice model and a training corpus; mapping is per transcript instead |
| Browser upload screen | the upload routes serve backend clients; no screen in this plan |
| Diarization quality benchmark | needs real fixtures and an independent review (the Q7 spike only checks fit and label consistency) |
| AWS Transcribe or other hosted adapters | the port and registry allow them later |
| Whisper fine-tuning on RPG vocabulary | no corpus or baseline |
| Filtering questions by speaker | not requested; `speakers` is stored and can enable it later |
| The question route itself (answering and generation) | owned by a question-answering plan (Q9); this plan adds session filters, visibility, provenance filtering and citation format to it |
| Users, campaigns and memberships | owned by RPG de Quinta; the RAG reads them from the delegation token (S12) |
| The RPG de Quinta side: issuing tokens, the routes that call the RAG, the campaign deletion hook, screens | a plan in the `rpg_de_quinta` repository (Q14), following its backend versioning and module rules |
| Removing one player's data when they leave a campaign or delete their RPG de Quinta account | covered for now by session deletion (Q5 answer); a redaction route is a follow-up |
| Replacing the audio of an existing session with a different recording | delete the session (S8) and upload again |

## Assumptions

| Assumption | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Speaker correction regenerates instead of patching in place | new chunk generation per session with atomic switch | keeps the token-ingestion immutability rule and makes failure harmless | y |
| Fix list from the plan review is applied (hash in worker, Strategy registry, `TimeRangeLocation`, explicit dependency, stage checkpoints, liveness) | as written in Shape and Landing | user delegated | y |
| Re-transcription source | requires a fresh upload whose SHA-256 matches the original | keeps the raw audio deletion policy; storing audio for re-runs costs 0.5–2 GB per session | y |
| Raw audio retention | delete right after the transcript is stored; 14-day sweeper as safety net | earliest safe moment; 14 days covers a CPU run plus backlog | y |
| Speaker cardinality per chunk | `speakers` list plus turn prefixes in text | RPG turns are short, so a chunk spans several speakers | y |
| Speaker mapping scope | per transcript generation only; no campaign-wide default | pyannote labels are not comparable across sessions or re-runs | y |
| Session visibility | `dm_only` by default; DM can switch to `campaign` at any time | a DM-prep recording must not reach players because a field was omitted | y |
| Who may upload, patch, retranscribe, change visibility and delete | only the DM of the campaign | the DM owns the recording and collects consent | y |
| Consent record | `consent_confirmed: true` plus the member ids who agreed, stored with the DM and timestamp | voice and names of players are personal data | y |
| Player erasure | a player who withdraws consent is handled by the DM deleting the session; a redaction route for one speaker's turns is a follow-up plan | redaction needs mapping entries tied to user ids, which this plan does not have | y |
| `campaign_id` on questions | optional; required only with session filters | rule and lore questions have no campaign | y |
| Idempotency on repeat uploads | same triple → existing ids; same session with another file, or same file in another session → `409` | avoids silent overwrite and accidental double ingestion | y |
| Session number source | sent by the caller; the RAG does not auto-increment | the calling app already numbers sessions | y |
| Default language | `pt`, overridable per upload | avoids auto-detection flipping on mixed PT/EN speech | y |
| GPU placement | one GPU shared by `ollama` and `rag-transcription` through device-plugin time-slicing (2 replicas); `rag-transcription` admits a stage only when free VRAM covers its measured requirement; whisperX `int8` and batch size from the Q7 spike; Ollama `OLLAMA_MAX_LOADED_MODELS=2` (embedding + generation), `OLLAMA_NUM_PARALLEL=1` | user chose a shared GPU; time-slicing gives no memory or fault isolation, so admission and the VRAM budget are what keep one workload from taking down the other | y |
| Transcription window | local test environment: GPU stages start only 02:00–08:00 (America/Sao_Paulo); production on AWS: window empty, transcription on its own GPU instance | keeps the shared 8 GB GPU free for questions during the day; in AWS the GPUs are separate | y |
| Questions answered while a transcription runs | slower answers are accepted; Ollama may partially offload to CPU while whisperX holds VRAM | consequence of the shared GPU | y |

**Open questions:**
- Q7 `blocks` spike (user agreed to run it): whisperX `large-v3` with diarization, `int8`, on one real 6–7 h session on the target machine with Ollama loaded on the same GPU; record peak VRAM and RAM per stage (these become the admission requirements of criterion 49), wall time, whether `SPEAKER_XX` labels stay consistent end to end, and whether the local cluster exposes the GPU to both pods. The user creates the Hugging Face account, accepts the pyannote terms and generates the read token; it goes into a local Kubernetes Secret, never into the repository.
- Q9 `blocks` S7 only: the question route comes from [question-answering](../question-answering/plan.md) (retrieval, generation, citations), built after token ingestion.
- Q14 `blocks go-live` the RPG de Quinta plan for its side of the integration: token issuing with an Ed25519 key, routes that call the RAG, the campaign deletion hook, and later the screens.
- Q12 `blocks go-live` scheduled as the last step of the build order: run the criterion 52 contract suite against Amazon S3 in the production AWS account, with each service's IAM role limited to the two buckets.

## Answers

- Q0 apply the review recommendations: "corrija o plano com suas recomendações" - Assumptions (regeneration, fix list), criteria 10, 12, 13, 14, 15, 30, 31, 34, 47
- Q1–Q6, Q11 and Q8 except GPU: "aceito suas recomendações em todas as perguntas" - Assumptions (re-transcription source, raw audio retention, speaker cardinality, mapping scope, visibility, who may act, consent, player erasure, `campaign_id`, idempotency, session number, language), criteria 3, 5, 7, 19, 22, 25, 26, 33, 41, 42
- Q7 run the spike: "sim" - Open questions Q7, criterion 49
- Q8 GPU placement: "gpu dividida" - Assumptions (GPU placement, questions during transcription), criteria 49, 50, 51
- Q10 production store: "Ceph RGW vai ser a escolha" - External behavior (Ceph RGW rows), Landing door 10, Changes underneath (infrastructure), criteria 1, 8, 22 (superseded by Q15)
- Q15 production store on AWS: "sim, usa S3 na produção" - External behavior (Amazon S3 row), Landing door 10, Changes underneath (infrastructure), criterion 52, Open questions Q12
- Q10 store for development and tests: "porem para desenvolvimento e testes siga com o SeaweedFS" - External behavior (SeaweedFS row), Landing door 10, Changes underneath (infrastructure), criterion 52, Open questions Q10 and Q12
- Q10 spike plan: "monte o plano para fazer isso" - criterion 52, [spikes/q10-seaweedfs.md](spikes/q10-seaweedfs.md), Open questions Q10
- Q10 run the spike: "sim, execute o teste do SeaweedFS" - criterion 1, criterion 52, External behavior (SeaweedFS row, sandbox), [spikes/q10/results.md](spikes/q10/results.md)
- Q9 who owns identity: "vai ser usado pelo RPG de Quinta" - criteria 7, 53, 54, 55, Out of scope (users, campaigns and memberships)
- Q13 delegation token: "confirmo o token de delegação" - Landing door 11, criteria 53, 54, 55
- Q7 HF account and token: "sim" - criterion 49 (spike requirements), Open questions Q7
- Q10 (question-answering) transcription window: "sim, transcrição só de madrugada" and "por enquanto vai ser um teste mas em produção vou usar aws então não deve ser um problema" - criterion 56, Assumptions (transcription window), Open questions Q15
- Q12 timing: "agende para ao final do plano executar" - criterion 52, Build order step 6, Open questions Q12
- token-ingestion Q9 changes to this plan: "aprovado" (to: the token-ingestion recommendations, Q9: its S0 delivers the SeaweedFS deployment and the lease) - criteria 12–16, 52, 53, Changes underneath (infrastructure), Landing doors 2 and 10, Build order step 2

## Sources

- [Token ingestion plan](../token-ingestion/plan.md) — dependency; components marked "delivered by token-ingestion"; criterion 5 and door 3 gain the audio variant
- [Ingestão e reindexação](../../../docs/ingestion.md) — chunk shape, idempotent key, safe reindex
- [Arquitetura C4](../../../docs/c4-architecture.md) — actors (Mestre, Jogador), Authorization Service, graph expansion, `POST /questions`
- [Execução on-premises](../../../docs/on-premises.md) — object storage as optional
- [ADR Neo4j como banco vetorial](../../../docs/adr/README.md)
- `rpg_de_quinta/backend/prisma/schema.prisma` (`Campaign`, `CampaignMember`, `CampaignSession`) and `rpg_de_quinta/backend/src/auth/` — the app that owns users, roles and sessions
