-- Run this once in Supabase: SQL Editor -> New query -> paste -> Run
create table if not exists universities (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null, deadline date, round text, majors text, notes text,
  sort int default 0, created_at timestamptz default now());
create table if not exists topics (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null, color text default '#6c4cf1',
  dos jsonb default '[]', donts jsonb default '[]', checks jsonb default '[]',
  created_at timestamptz default now());
create table if not exists prompts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  university_id uuid references universities(id) on delete cascade,
  topic_id uuid references topics(id) on delete set null,
  title text not null, question text, summary text,
  min_limit int, max_limit int, unit text default 'words',
  optional boolean default false, counts boolean default true,
  pick_group text, shared_limit int,
  example text, notes jsonb default '[]',
  content text default '', checklist jsonb default '[]',
  dos jsonb default '[]', donts jsonb default '[]',
  done boolean default false, sort int default 0,
  updated_at timestamptz default now(), created_at timestamptz default now());
create table if not exists drafts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  prompt_id uuid not null references prompts(id) on delete cascade,
  content text, word_count int, label text, created_at timestamptz default now());
alter table universities enable row level security;
alter table topics enable row level security;
alter table prompts enable row level security;
alter table drafts enable row level security;
create policy "own rows" on universities for all using (auth.uid()=user_id) with check (auth.uid()=user_id);
create policy "own rows" on topics for all using (auth.uid()=user_id) with check (auth.uid()=user_id);
create policy "own rows" on prompts for all using (auth.uid()=user_id) with check (auth.uid()=user_id);
create policy "own rows" on drafts for all using (auth.uid()=user_id) with check (auth.uid()=user_id);
