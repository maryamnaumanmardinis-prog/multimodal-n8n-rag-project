-- Multimodal RAG: Marina Bay Sands
-- Run once in the Supabase SQL Editor.

create extension if not exists vector with schema extensions;

create table if not exists public.documents_multimodal (
  id             bigint generated always as identity primary key,
  chunk_key      text not null unique,          -- Drive file ID (one chunk per file)
  drive_file_id  text not null,
  file_name      text not null,
  modality       text not null check (modality in ('pdf','image','audio','video','text')),
  mime_type      text,
  page_start     integer,                       -- original page numbers (PDF)
  page_end       integer,
  time_start_sec numeric,                       -- seconds in original recording (audio/video)
  time_end_sec   numeric,
  summary        text,                          -- unused (answers come from raw files); kept for future use
  metadata       jsonb not null default '{}'::jsonb,
  embedding      extensions.vector(1536) not null,
  created_at     timestamptz not null default now()
);

-- Fast approximate nearest-neighbour search (cosine distance)
create index if not exists documents_multimodal_embedding_hnsw
  on public.documents_multimodal
  using hnsw (embedding extensions.vector_cosine_ops);

-- Lock the table: only the secret key (used by n8n) can read/write.
alter table public.documents_multimodal enable row level security;

-- Search function called by n8n via /rest/v1/rpc/match_documents_multimodal
create or replace function public.match_documents_multimodal(
  query_embedding extensions.vector(1536),
  match_count     int  default 5,
  filter_modality text default null
)
returns table (
  id bigint, drive_file_id text, file_name text, modality text, mime_type text,
  page_start int, page_end int, time_start_sec numeric, time_end_sec numeric,
  metadata jsonb, similarity float
)
language sql stable
set search_path = public, extensions
as $$
  select d.id, d.drive_file_id, d.file_name, d.modality, d.mime_type,
         d.page_start, d.page_end, d.time_start_sec, d.time_end_sec,
         d.metadata, 1 - (d.embedding <=> query_embedding) as similarity
  from public.documents_multimodal d
  where filter_modality is null or d.modality = filter_modality
  order by d.embedding <=> query_embedding
  limit match_count;
$$;
