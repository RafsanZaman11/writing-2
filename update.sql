-- Application Hub update. Run once in Supabase: SQL Editor -> New query -> paste -> Run.
-- Safe to run again. It only ADDS things and never deletes your essays.

create extension if not exists pgcrypto;

create table if not exists workspaces (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid references auth.users(id) on delete set null,
  name text default 'My applications',
  about text default '',
  created_at timestamptz default now());
alter table workspaces add column if not exists about text default '';

create table if not exists members (
  workspace_id uuid not null references workspaces(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  email text, role text default 'editor',
  primary key (workspace_id, user_id));

alter table universities add column if not exists workspace_id uuid references workspaces(id) on delete cascade;
alter table topics       add column if not exists workspace_id uuid references workspaces(id) on delete cascade;
alter table prompts      add column if not exists workspace_id uuid references workspaces(id) on delete cascade;
alter table drafts       add column if not exists workspace_id uuid references workspaces(id) on delete cascade;
alter table prompts add column if not exists submitted boolean default false;
alter table prompts add column if not exists submitted_at timestamptz;
alter table prompts add column if not exists ideas text default '';
alter table prompts add column if not exists updated_by text;

create table if not exists doc_states (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references workspaces(id) on delete cascade,
  key text not null, state text not null,
  updated_at timestamptz default now(),
  unique (workspace_id, key));

create table if not exists comments (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references workspaces(id) on delete cascade,
  prompt_id uuid not null references prompts(id) on delete cascade,
  user_id uuid references auth.users(id) on delete set null,
  author text, quote text, body text not null,
  parent_id uuid references comments(id) on delete cascade,
  resolved boolean default false,
  created_at timestamptz default now());

-- Move your existing data into a shared workspace (keeps everything)
do $$
declare r record; w uuid;
begin
  for r in select distinct user_id from (
      select user_id from universities where workspace_id is null
      union select user_id from topics where workspace_id is null
      union select user_id from prompts where workspace_id is null
      union select user_id from drafts where workspace_id is null) x loop
    select id into w from workspaces where owner_id = r.user_id limit 1;
    if w is null then
      insert into workspaces(owner_id) values (r.user_id) returning id into w;
    end if;
    insert into members(workspace_id, user_id, email, role)
      select w, r.user_id, (select email from auth.users where id = r.user_id), 'owner'
      on conflict do nothing;
    update universities set workspace_id = w where user_id = r.user_id and workspace_id is null;
    update topics       set workspace_id = w where user_id = r.user_id and workspace_id is null;
    update prompts      set workspace_id = w where user_id = r.user_id and workspace_id is null;
    update drafts       set workspace_id = w where user_id = r.user_id and workspace_id is null;
  end loop;
end $$;

create or replace function public.is_member(w uuid) returns boolean
language sql security definer set search_path = public stable as $$
  select exists (select 1 from public.members where workspace_id = w and user_id = auth.uid())
$$;

create or replace function public.invite_member(ws uuid, invitee_email text) returns text
language plpgsql security definer set search_path = public as $$
declare uid uuid;
begin
  if not exists (select 1 from public.members where workspace_id = ws and user_id = auth.uid()) then
    raise exception 'Not allowed';
  end if;
  select id into uid from auth.users where lower(email) = lower(trim(invitee_email));
  if uid is null then return 'not_found'; end if;
  insert into public.members(workspace_id, user_id, email, role)
    values (ws, uid, lower(trim(invitee_email)), 'editor') on conflict do nothing;
  return 'ok';
end $$;
grant execute on function public.invite_member(uuid, text) to authenticated;
grant execute on function public.is_member(uuid) to authenticated;

alter table workspaces enable row level security;
alter table members    enable row level security;
alter table doc_states enable row level security;
alter table comments   enable row level security;

drop policy if exists "own rows" on universities;
drop policy if exists "own rows" on topics;
drop policy if exists "own rows" on prompts;
drop policy if exists "own rows" on drafts;
drop policy if exists ws_all on universities; drop policy if exists ws_all on topics;
drop policy if exists ws_all on prompts; drop policy if exists ws_all on drafts;
drop policy if exists ws_all on doc_states; drop policy if exists ws_all on comments;
drop policy if exists ws_sel on workspaces; drop policy if exists ws_upd on workspaces;
drop policy if exists mem_sel on members;

create policy ws_all on universities for all using (is_member(workspace_id)) with check (is_member(workspace_id));
create policy ws_all on topics       for all using (is_member(workspace_id)) with check (is_member(workspace_id));
create policy ws_all on prompts      for all using (is_member(workspace_id)) with check (is_member(workspace_id));
create policy ws_all on drafts       for all using (is_member(workspace_id)) with check (is_member(workspace_id));
create policy ws_all on doc_states   for all using (is_member(workspace_id)) with check (is_member(workspace_id));
create policy ws_all on comments     for all using (is_member(workspace_id)) with check (is_member(workspace_id));
create policy ws_sel on workspaces for select using (is_member(id));
create policy ws_upd on workspaces for update using (is_member(id));
create policy mem_sel on members for select using (is_member(workspace_id));

grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
alter default privileges in schema public grant select, insert, update, delete on tables to authenticated;

-- Live updates between you and your collaborator
do $$ begin
  begin alter publication supabase_realtime add table prompts; exception when others then null; end;
  begin alter publication supabase_realtime add table comments; exception when others then null; end;
  begin alter publication supabase_realtime add table drafts; exception when others then null; end;
end $$;
