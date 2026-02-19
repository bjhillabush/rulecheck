# RuleCheck - Board Game Rules Assistant

## Context

Board gamers frequently struggle to find specific rules in lengthy rulebooks or resolve ambiguous situations. Currently this means flipping through 50+ page manuals and searching BGG forums manually. RuleCheck solves this with a mobile app that uses RAG + LLM to answer rules questions with cited, trustworthy sources.

**Key principle:** Accuracy over speed. Wrong answers destroy trust. The app should say "I don't know" rather than guess.

---

## Tech Stack

| Layer | Technology | Why |
|-------|-----------|-----|
| Mobile | **Expo (React Native)** | Cross-platform, beginner-friendly, great Supabase integration |
| Backend | **Python + FastAPI** | Best AI/ML ecosystem, async, auto-generated API docs |
| Database | **Supabase** (Postgres + pgvector + Auth + Storage) | All-in-one: relational DB, vector search, auth, PDF storage |
| LLM | **Claude API** (Haiku default, Sonnet for complex) | Citations API is purpose-built for RAG with source attribution |
| Embeddings | **Local `all-MiniLM-L6-v2`** (dev) -> **OpenAI text-embedding-3-small** (prod) | Free locally, swap to OpenAI later for better quality |
| RAG approach | **Direct implementation** (no LangChain) | ~100 lines of clear Python, easier to learn and debug |
| Background jobs | **Celery + Redis** | Handles slow BGG fetching and PDF processing async |
| PDF extraction | **PyMuPDF** | Fast, preserves page numbers |
| Hosting (dev) | **Local FastAPI + ngrok** + **Supabase free tier** | $0 infra, ~$1-3/mo Claude API usage |
| Hosting (prod) | **Railway** + **Supabase Pro** + **EAS** | ~$30-35/mo + LLM usage when ready for users |

### Cost Strategy
- **During development:** Run FastAPI locally, free Supabase tier, local embeddings. Only cost is Claude API pay-per-use (~$1-3/mo).
- **When ready for beta testers:** Deploy to Railway (~$5-7/mo), upgrade Supabase if needed ($25/mo).
- **Caching saves money:** Same question about the same game returns cached answer ($0 LLM cost).

---

## Architecture Overview

```
           Expo Mobile App
                |
       Supabase Auth (JWT)
                |
        +-------+-------+
        |               |
   Supabase DB      FastAPI Backend
   (pgvector,       (RAG pipeline,
    auth,            BGG fetcher,
    storage)         PDF processor)
                      |        |
                  Claude    BGG XML
                  API       API2
```

---

## Data Pipeline

### BGG Forum Ingestion (on-demand per game)
1. User searches a game -> BGG search API returns game ID
2. If game not yet indexed, trigger background worker:
   - `forumlist` endpoint -> get "Rules" forum ID
   - `forum` endpoint -> get all thread listings (50/page)
   - `thread` endpoint -> get full post text (5-second rate limit between requests)
   - Chunk posts (500 tokens, 50 overlap), embed, store in `chunks` table
3. Metadata preserved: thread URL, author, vote count, designer flag
4. Priority: Rules forum first, then FAQ/errata-titled threads

### PDF Rulebook Processing
1. User uploads PDF -> stored in Supabase Storage
2. PyMuPDF extracts text with page numbers preserved
3. Chunk by section headers when detectable, else 500-token windows
4. Each chunk tagged with page number(s), embed, store in `chunks` table

### On-Demand Indexing Strategy
- Games are indexed the first time someone asks about them
- States: `not_indexed` -> `indexing` -> `partially_indexed` -> `fully_indexed`
- Partial indexes are usable immediately (first ~40 threads take ~4 min)
- Full index of a popular game (~500 threads) takes ~42 min in background
- Re-check for new threads every 30 days

---

## RAG Query Pipeline

```
User question ("Can I trade on another player's turn in Catan?")
  |
  v
1. QUERY ANALYSIS - Extract game, classify question type
  |
  v
2. RETRIEVAL - Embed question, vector search chunks table filtered by game_id, top 15 results
  |
  v
3. RE-RANK - Score chunks on relevance (Claude Haiku for cheap binary relevance), keep top 5-8
  |
  v
4. GENERATE - Claude with Citations API, system prompt enforces:
   - Answer ONLY from provided sources
   - Cite every claim with [Source N]
   - Rate confidence: HIGH / MEDIUM / LOW
   - Distinguish OFFICIAL (rulebook) vs COMMUNITY (BGG)
   - If unsure, say "I couldn't find a definitive answer"
  |
  v
5. RESPONSE - Structured JSON with answer, confidence, citations array
```

### Confidence Scoring
- **Source authority** (40%): Rulebook > publisher FAQ > designer post > high-vote BGG > low-vote BGG
- **Source agreement** (35%): All agree = high, split = low
- **Retrieval quality** (25%): Cosine similarity of top chunks
- Final: >= 0.75 = HIGH, 0.45-0.74 = MEDIUM, < 0.45 = LOW

---

## Database Schema (key tables)

- **`games`** - BGG game ID, name, year, index_status, last_indexed_at
- **`bgg_threads`** - Thread ID, game_id, title, thread_url
- **`bgg_posts`** - Post ID, thread_id, author, body, thumbs_up, is_designer_post
- **`rulebooks`** - UUID, game_id, uploaded_by, storage_path, processing_status
- **`chunks`** - UUID, game_id, source_type (bgg_post|rulebook), text, metadata (JSONB), embedding (vector 1536)
- **`questions`** - UUID, user_id, game_id, question_text, answer_text, confidence, citations (JSONB) - serves as cache
- **`answer_feedback`** - UUID, question_id, rating (helpful|wrong|incomplete), correction_text

---

## API Endpoints

| Method | Path | Description |
|--------|------|-------------|
| GET | `/v1/games/search?q=` | Search BGG for games |
| GET | `/v1/games/{id}` | Game details + index status |
| POST | `/v1/games/{id}/ask` | Ask a rules question (core feature) |
| POST | `/v1/games/{id}/rulebooks` | Upload a PDF rulebook |
| GET | `/v1/games/{id}/index-status` | Check indexing progress |
| POST | `/v1/games/{id}/index` | Trigger indexing manually |
| POST | `/v1/questions/{id}/feedback` | Submit answer feedback |

---

## MVP Phased Build Plan

### Phase 1: Core Loop (Weeks 1-6)
Search a game, ask a question, get a cited answer from BGG data.

1. Expo app scaffolding (search, question, answer screens) + Supabase setup
2. FastAPI backend + BGG game search proxy endpoint
3. BGG indexing pipeline (fetch Rules forum threads, chunk, embed, store)
4. RAG query pipeline (vector search -> Claude -> cited answer)
5. Claude Citations API integration + confidence scoring
6. Polish: loading states, error handling, on-demand indexing UX

### Phase 2: PDF Rulebooks (Weeks 7-10)
7. PDF upload flow (Expo document picker -> Supabase Storage)
8. PDF processing pipeline (PyMuPDF -> chunk with page numbers -> embed)
9. Citation rendering for PDFs (page numbers, "view in PDF")
10. Multi-source answers (rulebook + BGG citations combined)

### Phase 3: Production Hardening (Weeks 11-14)
- User accounts + question history
- Response caching (same question = cached answer, no LLM cost)
- Rate limiting, error monitoring (Sentry), analytics
- Push notifications when indexing completes

### Phase 4: Growth (Weeks 15+)
- Community corrections ("this answer is wrong" button)
- Pre-index top 200 popular games
- Offline mode, similar question suggestions, sharing

---

## Verification Plan

1. **Unit test the RAG pipeline** - Mock Claude API, verify citations are correctly parsed and confidence is computed
2. **Integration test BGG indexing** - Index a real game (e.g., Catan, game ID 13), verify threads and chunks are stored
3. **End-to-end test** - Ask "Can I trade on another player's turn in Catan?" and verify the answer references page 7 of the rulebook and/or relevant BGG threads
4. **Test PDF upload** - Upload a Catan rulebook PDF, verify page numbers are preserved in chunks
5. **Test confidence edge cases** - Ask an obscure question with no good sources, verify LOW confidence and "I don't know" response
6. **Mobile testing** - Run on Expo Go (iOS + Android simulators), test full flow from search to answer
