-- RuleCheck Initial Schema
-- Requires pgvector extension

create extension if not exists vector;

-- Games table (BGG metadata)
create table games (
  id bigint primary key,  -- BGG game ID
  name text not null,
  year_published integer,
  thumbnail_url text,
  index_status text not null default 'not_indexed'
    check (index_status in ('not_indexed', 'indexing', 'partially_indexed', 'fully_indexed')),
  threads_indexed integer not null default 0,
  threads_total integer,
  last_indexed_at timestamptz,
  created_at timestamptz not null default now()
);

-- BGG threads
create table bgg_threads (
  id bigint primary key,  -- BGG thread ID
  game_id bigint not null references games(id),
  title text not null,
  thread_url text not null,
  num_articles integer,
  last_fetched_at timestamptz,
  created_at timestamptz not null default now()
);

create index idx_bgg_threads_game_id on bgg_threads(game_id);

-- BGG posts
create table bgg_posts (
  id bigint primary key,  -- BGG article ID
  thread_id bigint not null references bgg_threads(id),
  author text,
  body text not null,
  post_date timestamptz,
  thumbs_up integer not null default 0,
  is_designer_post boolean not null default false,
  created_at timestamptz not null default now()
);

create index idx_bgg_posts_thread_id on bgg_posts(thread_id);

-- Rulebooks (uploaded PDFs)
create table rulebooks (
  id uuid primary key default gen_random_uuid(),
  game_id bigint not null references games(id),
  uploaded_by uuid,  -- Supabase auth user ID
  filename text not null,
  storage_path text not null,
  page_count integer,
  processing_status text not null default 'pending'
    check (processing_status in ('pending', 'processing', 'completed', 'failed')),
  created_at timestamptz not null default now()
);

create index idx_rulebooks_game_id on rulebooks(game_id);

-- Chunks (embeddings for RAG)
create table chunks (
  id uuid primary key default gen_random_uuid(),
  game_id bigint not null references games(id),
  source_type text not null check (source_type in ('bgg_post', 'rulebook')),
  source_id text not null,  -- bgg_post ID or rulebook UUID
  text text not null,
  metadata jsonb not null default '{}',
  embedding vector(384),  -- 384 for all-MiniLM-L6-v2; change to 1536 for OpenAI
  created_at timestamptz not null default now()
);

create index idx_chunks_game_id on chunks(game_id);
create index idx_chunks_embedding on chunks using ivfflat (embedding vector_cosine_ops) with (lists = 100);

-- Questions (also serves as cache)
create table questions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid,
  game_id bigint not null references games(id),
  question_text text not null,
  answer_text text,
  confidence text check (confidence in ('HIGH', 'MEDIUM', 'LOW')),
  citations jsonb,
  created_at timestamptz not null default now()
);

create index idx_questions_game_id on questions(game_id);
create index idx_questions_user_id on questions(user_id);

-- Answer feedback
create table answer_feedback (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references questions(id),
  user_id uuid,
  rating text not null check (rating in ('helpful', 'wrong', 'incomplete')),
  correction_text text,
  created_at timestamptz not null default now()
);

create index idx_answer_feedback_question_id on answer_feedback(question_id);
