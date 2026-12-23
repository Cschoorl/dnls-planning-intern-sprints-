-- Sprintbord: tabellen en toegang.
-- Draai dit in Supabase > SQL Editor. Het script is herhaalbaar.
--
-- Toegang werkt met één gedeelde teamcode. De pagina stuurt de code mee als header
-- "x-team-code"; de database vergelijkt de hash ervan met public.access. Zonder de
-- juiste code is geen enkele rij leesbaar of schrijfbaar.

-- Opruimen van de eerdere opzet met persoonlijke accounts.
drop policy if exists members_read on public.members;
drop policy if exists sprints_team on public.sprints;
drop policy if exists events_team on public.events;
drop policy if exists tasks_team on public.tasks;
drop function if exists public.is_member();
drop table if exists public.members;

-- De hash van de teamcode. Eén rij; niet bereikbaar via de API.
create table if not exists public.access (
  id        int primary key default 1 check (id = 1),
  code_hash text not null
);
alter table public.access enable row level security;
revoke all on public.access from anon, authenticated;

create or replace function public.has_access()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.access a
    where a.code_hash = encode(sha256(convert_to(coalesce(
      nullif(current_setting('request.headers', true), '')::json ->> 'x-team-code', ''), 'UTF8')), 'hex')
  );
$$;
revoke all on function public.has_access() from public;
grant execute on function public.has_access() to anon, authenticated;

-- Namen in het toewijsmenu.
create table if not exists public.team (
  slug text primary key,               -- korte id die bij een taak als eigenaar wordt opgeslagen
  name text not null,
  sort int  not null default 0
);

create table if not exists public.sprints (
  id         text primary key,
  label      text not null,            -- "Sprint 1"
  title      text not null default '',
  start_date date not null,
  end_date   date not null,
  doel       text not null default '',
  klaar      text not null default '',
  check (start_date <= end_date)
);

create table if not exists public.events (
  id     text primary key,
  day    date not null,
  kind   text not null check (kind in ('link', 'demo', 'feedback')),
  title  text not null,
  detail text not null default ''
);

create table if not exists public.tasks (
  id         text primary key,
  title      text not null,
  sprint     text not null,
  track      text not null default 'overig',
  status     text not null default 'todo' check (status in ('todo', 'doing', 'review', 'done')),
  owner      text not null default '',  -- één of meer team.slug met een komma ertussen ("caesar,max"), of leeg
  subs       jsonb not null default '[]'::jsonb,
  notes      text not null default '',
  added      boolean not null default false,
  sort_order double precision not null default 0,
  updated_at timestamptz not null default now()
);
create index if not exists tasks_sprint_idx on public.tasks (sprint);

create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end;
$$;
drop trigger if exists tasks_touch on public.tasks;
create trigger tasks_touch before update on public.tasks
  for each row execute function public.touch_updated_at();

-- Row level security: alles loopt via de teamcode.
alter table public.team    enable row level security;
alter table public.sprints enable row level security;
alter table public.events  enable row level security;
alter table public.tasks   enable row level security;

drop policy if exists team_code on public.team;
create policy team_code on public.team
  for select to anon, authenticated using ((select public.has_access()));

drop policy if exists sprints_code on public.sprints;
create policy sprints_code on public.sprints
  for all to anon, authenticated
  using ((select public.has_access())) with check ((select public.has_access()));

drop policy if exists events_code on public.events;
create policy events_code on public.events
  for all to anon, authenticated
  using ((select public.has_access())) with check ((select public.has_access()));

drop policy if exists tasks_code on public.tasks;
create policy tasks_code on public.tasks
  for all to anon, authenticated
  using ((select public.has_access())) with check ((select public.has_access()));

-- Userflows: gebruikers, flows en open vragen.
create table if not exists public.flows (
  id         text primary key,          -- korte code, zoals W1
  part       text not null check (part in ('gebruikers', 'website', 'portaal', 'crm', 'cms', 'aanvraag', 'vragen')),
  title      text not null,
  who        text not null default '',
  note       text not null default '',  -- toelichting, antwoord, of bij gebruikers de codes van de flows
  steps      jsonb not null default '[]'::jsonb,
  sort_order double precision not null default 0,
  updated_at timestamptz not null default now()
);
drop trigger if exists flows_touch on public.flows;
create trigger flows_touch before update on public.flows
  for each row execute function public.touch_updated_at();
alter table public.flows enable row level security;
grant select, insert, update, delete on public.flows to anon, authenticated;
drop policy if exists flows_code on public.flows;
create policy flows_code on public.flows
  for all to anon, authenticated
  using ((select public.has_access())) with check ((select public.has_access()));

-- De teamcode instellen of wijzigen (vervang de tekst tussen de aanhalingstekens):
--   insert into public.access (id, code_hash)
--   values (1, encode(sha256(convert_to('KIES-EEN-LANGE-CODE', 'UTF8')), 'hex'))
--   on conflict (id) do update set code_hash = excluded.code_hash;
