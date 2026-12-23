-- Klantportaal: tabellen en toegang.
-- Draai dit in Supabase > SQL Editor, na schema.sql. Het script is herhaalbaar en wijzigt niets aan de bestaande tabellen.
--
-- De klant logt in met een eigen account (Supabase Auth) en krijgt nooit rechten op de tabellen van het bord.
-- De enige ingang is portal_overview(). Die geeft alleen terug wat het team op "zichtbaar" heeft gezet.
-- Titels en teksten komen uit portal_items, niet van het bord: een interne titel of notitie lekt dus niet mee.

-- Wie mag inloggen op het portaal. Niet bereikbaar via de API.
create table if not exists public.portal_members (
  user_id uuid primary key references auth.users (id) on delete cascade,
  name    text not null default ''
);
alter table public.portal_members enable row level security;
revoke all on public.portal_members from anon, authenticated;

-- Wat de klant ziet van sprints, taken en momenten. Geen rij, of shown = false: niet zichtbaar.
create table if not exists public.portal_items (
  id    text primary key,               -- "task:<id>", "sprint:<id>" of "event:<id>"
  kind  text not null check (kind in ('sprint', 'task', 'event')),
  ref   text not null,                  -- id in tasks, sprints of events
  shown boolean not null default false,
  title text not null default '',       -- titel zoals de klant hem leest
  note  text not null default '',       -- toelichting voor de klant
  due   date,                           -- alleen bij taken: uiterlijk nodig op
  check (id = kind || ':' || ref)
);

-- Berichten over de voortgang en links naar documenten of de testomgeving.
create table if not exists public.portal_posts (
  id         text primary key,
  kind       text not null check (kind in ('update', 'link', 'vraag')),
  title      text not null default '',
  body       text not null default '',
  url        text not null default '' check (url = '' or url ~ '^https://'),
  created_at timestamptz not null default now(),
  shown      boolean not null default true,  -- concepten staan op false
  due        date                            -- alleen bij een vraag: graag vóór deze datum
);
-- Voor een bestaande database: de soorten en de kolommen bijwerken.
alter table public.portal_posts drop constraint if exists portal_posts_kind_check;
alter table public.portal_posts add constraint portal_posts_kind_check check (kind in ('update', 'link', 'vraag'));
alter table public.portal_posts add column if not exists shown boolean not null default true;
alter table public.portal_posts add column if not exists due date;

-- Feedback van DNLS: op een vraag van het team, of algemeen. Alleen het team leest dit.
create table if not exists public.portal_feedback (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users (id) on delete cascade,
  name       text not null default '',
  ref        text not null default '',   -- id van een vraag in portal_posts, of leeg voor algemene feedback
  body       text not null check (length(btrim(body)) between 1 and 4000),
  created_at timestamptz not null default now(),
  done       boolean not null default false
);
alter table public.portal_feedback enable row level security;
revoke all on public.portal_feedback from anon, authenticated;
grant select, update on public.portal_feedback to anon, authenticated;
drop policy if exists portal_feedback_code on public.portal_feedback;
create policy portal_feedback_code on public.portal_feedback
  for all to anon, authenticated
  using ((select public.has_access())) with check ((select public.has_access()));

-- Het team vult deze tabellen met de SQL Editor (zie README); er is geen beheerpagina.
alter table public.portal_items enable row level security;
alter table public.portal_posts enable row level security;
grant select, insert, update, delete on public.portal_items, public.portal_posts to anon, authenticated;

drop policy if exists portal_items_code on public.portal_items;
create policy portal_items_code on public.portal_items
  for all to anon, authenticated
  using ((select public.has_access())) with check ((select public.has_access()));

drop policy if exists portal_posts_code on public.portal_posts;
create policy portal_posts_code on public.portal_posts
  for all to anon, authenticated
  using ((select public.has_access())) with check ((select public.has_access()));

-- De inhoud van het portaal. Alles wat hier niet staat, kan de klant niet opvragen.
-- Een taak telt alleen mee als zijn sprint ook zichtbaar is. "review" is intern en heet voor de klant gewoon bezig.
create or replace function public.portal_data()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'sprints', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', s.id, 'label', s.label, 'start', s.start_date, 'end', s.end_date, 'title', i.title, 'note', i.note
      ) order by s.start_date)
      from public.sprints s
      join public.portal_items i on i.kind = 'sprint' and i.ref = s.id and i.shown), '[]'::jsonb),
    'tasks', coalesce((
      select jsonb_agg(jsonb_build_object(
        'sprint', t.sprint, 'title', i.title, 'note', i.note, 'due', i.due, 'for_client', t.track = 'dnls',
        'status', case t.status when 'done' then 'done' when 'todo' then 'todo' else 'doing' end
      ) order by t.sort_order, i.title)
      from public.tasks t
      join public.portal_items i on i.kind = 'task' and i.ref = t.id and i.shown
      join public.portal_items si on si.kind = 'sprint' and si.ref = t.sprint and si.shown
      join public.sprints s on s.id = t.sprint), '[]'::jsonb),
    'events', coalesce((
      select jsonb_agg(jsonb_build_object('day', e.day, 'kind', e.kind, 'title', i.title, 'note', i.note) order by e.day)
      from public.events e
      join public.portal_items i on i.kind = 'event' and i.ref = e.id and i.shown), '[]'::jsonb),
    'posts', coalesce((
      select jsonb_agg(jsonb_build_object(
        'kind', p.kind, 'title', p.title, 'body', p.body, 'url', p.url, 'created_at', p.created_at
      ) order by p.created_at desc)
      from public.portal_posts p where p.kind <> 'vraag' and p.shown), '[]'::jsonb),
    'vragen', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'title', p.title, 'body', p.body, 'due', p.due, 'created_at', p.created_at,
        'answers', coalesce((
          select jsonb_agg(jsonb_build_object('name', f.name, 'body', f.body, 'created_at', f.created_at, 'mine', f.user_id = (select auth.uid())) order by f.created_at)
          from public.portal_feedback f where f.ref = p.id), '[]'::jsonb)
      ) order by p.due nulls last, p.created_at)
      from public.portal_posts p where p.kind = 'vraag' and p.shown), '[]'::jsonb)
  );
$$;
revoke all on function public.portal_data() from public, anon, authenticated;

-- Feedback sturen. Alleen voor leden van het portaal; een vraag moet bestaan en zichtbaar zijn.
create or replace function public.portal_feedback_send(p_ref text, p_body text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.portal_members m where m.user_id = (select auth.uid())) then
    raise exception 'geen toegang' using errcode = '42501';
  end if;
  if p_ref <> '' and not exists (select 1 from public.portal_posts p where p.id = p_ref and p.kind = 'vraag' and p.shown) then
    raise exception 'onbekende vraag' using errcode = '22023';
  end if;
  insert into public.portal_feedback (user_id, name, ref, body)
  select m.user_id, m.name, p_ref, btrim(p_body) from public.portal_members m where m.user_id = (select auth.uid());
end;
$$;
revoke all on function public.portal_feedback_send(text, text) from public, anon, authenticated;
grant execute on function public.portal_feedback_send(text, text) to authenticated;

-- Voor de klant: alleen met een account dat in portal_members staat. Anders komt er niets terug.
create or replace function public.portal_overview()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object('name', m.name) || public.portal_data()
  from public.portal_members m
  where m.user_id = (select auth.uid());
$$;
revoke all on function public.portal_overview() from public, anon, authenticated;
grant execute on function public.portal_overview() to authenticated;

-- Voor het team: precies hetzelfde beeld, met de teamcode.
create or replace function public.portal_preview()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case when public.has_access() then jsonb_build_object('name', '') || public.portal_data() end;
$$;
revoke all on function public.portal_preview() from public, anon, authenticated;
grant execute on function public.portal_preview() to anon, authenticated;

-- Iemand toegang geven. Maak eerst het account aan: Authentication > Users > Add user > Create new user,
-- met een lang wachtwoord en "Auto Confirm User" aan. Draai daarna, met het juiste adres en de juiste naam:
--   insert into public.portal_members (user_id, name)
--   select id, 'Voornaam' from auth.users where email = 'naam@voorbeeld.nl'
--   on conflict (user_id) do update set name = excluded.name;
-- Toegang intrekken: verwijder de gebruiker onder Authentication > Users.
