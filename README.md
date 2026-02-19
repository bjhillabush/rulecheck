# RuleCheck - Board Game Rules Assistant

A mobile app that answers board game rules questions using RAG (Retrieval-Augmented Generation) with cited sources from official rulebooks and BoardGameGeek forums.

## Key Features

- **Search any board game** via BoardGameGeek's database
- **Ask rules questions** and get answers with source citations
- **Upload PDF rulebooks** for page-referenced answers
- **Confidence scoring** so you know when to trust the answer
- **Source attribution** distinguishing official rules from community interpretations

## Tech Stack

- **Mobile:** Expo (React Native)
- **Backend:** Python + FastAPI
- **Database:** Supabase (Postgres + pgvector + Auth + Storage)
- **LLM:** Claude API with Citations
- **Embeddings:** all-MiniLM-L6-v2 (dev) / OpenAI text-embedding-3-small (prod)

## Project Structure

```
backend/          # FastAPI backend with RAG pipeline
mobile/           # Expo React Native app
supabase/         # Database migrations
```

## Getting Started

See [PLAN.md](PLAN.md) for the full project blueprint and phased build plan.

## Development

### Backend
```bash
cd backend
pip install -r requirements.txt
uvicorn app.main:app --reload
```

### Mobile
```bash
cd mobile
npx expo start
```

## License

MIT
