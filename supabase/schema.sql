-- Sprintbord: tabellen, toegang en realtime.
-- Draai dit één keer in Supabase > SQL Editor. Het script is herhaalbaar.

-- Teamleden. Alleen wie hier met zijn e-mailadres in staat, kan gegevens lezen en wijzigen.
create table if not exists public.members (
  email text primary key,
  slug  text not null unique,          -- korte id die bij een taak als eigenaar wordt opgeslagen, bijvoorbeeld "max"
  name  text not null,
  sort  int  not null default 0
);

create or replace function public.is_member()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.members
    where lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;
revoke all on function public.is_member() from public, anon;
grant execute on function public.is_member() to authenticated;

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
  owner      text not null default '',  -- members.slug, of leeg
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

-- Row level security: niets is leesbaar zonder login én lidmaatschap.
alter table public.members enable row level security;
alter table public.sprints enable row level security;
alter table public.events  enable row level security;
alter table public.tasks   enable row level security;

drop policy if exists members_read on public.members;
create policy members_read on public.members
  for select to authenticated using (public.is_member());

drop policy if exists sprints_team on public.sprints;
create policy sprints_team on public.sprints
  for all to authenticated using (public.is_member()) with check (public.is_member());

drop policy if exists events_team on public.events;
create policy events_team on public.events
  for all to authenticated using (public.is_member()) with check (public.is_member());

drop policy if exists tasks_team on public.tasks;
create policy tasks_team on public.tasks
  for all to authenticated using (public.is_member()) with check (public.is_member());

-- Realtime, zodat wijzigingen van de een direct bij de ander verschijnen.
do $$
declare t text;
begin
  foreach t in array array['tasks', 'sprints', 'events'] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;
