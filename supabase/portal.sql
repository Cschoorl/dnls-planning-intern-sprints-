-- Klantportaal: tabellen en toegang.
-- Draai dit in Supabase > SQL Editor, na schema.sql. Het script is herhaalbaar.
--
-- De klant opent het portaal met een eigen toegangscode (geen account, geen wachtwoord) en krijgt nooit rechten op
-- de tabellen van het bord. De code is een andere dan de teamcode en geeft alleen toegang tot portal_overview().
-- Die functie geeft het sprintbord terug zoals het team het ziet, maar alleen om te lezen en zonder:
-- eigenaren, notities, de tekst van onderdelen, userflows en taken die op "intern" staan.
-- Van een sprint die nog op slot staat, gaan alleen naam, titel en datums mee.

-- Kolommen op het bord die het portaal gebruikt (staan ook in schema.sql).
alter table public.tasks add column if not exists intern boolean not null default false;
alter table public.sprints add column if not exists gebouwd text not null default '';
alter table public.sprints add column if not exists feedback text not null default '';
-- Uitleg voor de klant, en of een sprint voor de klant open staat. Een nieuwe sprint begint op slot.
-- Alleen de eerste keer: sprints die al begonnen zijn, gaan open. Daarna zet het team ze zelf open, onder Beheer in het sprintbord.
alter table public.sprints add column if not exists uitleg text not null default '';
do $$
begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'sprints' and column_name = 'portaal_open') then
    alter table public.sprints add column portaal_open boolean not null default false;
    update public.sprints set portaal_open = true where start_date <= current_date;
  end if;
end;
$$;

-- Wie het portaal mag openen: per persoon een eigen code. Hier staat alleen de hash; de code zelf staat nergens.
-- Het team maakt codes aan en trekt ze in in het sprintbord onder Beheer. Een klant kan deze tabel niet lezen.
create table if not exists public.portal_codes (
  id         uuid primary key default gen_random_uuid(),
  name       text not null check (length(btrim(name)) between 1 and 80),
  code_hash  text not null unique check (code_hash ~ '^[0-9a-f]{64}$'),  -- sha256 van de code, als hex
  created_at timestamptz not null default now()
);
alter table public.portal_codes enable row level security;
revoke all on public.portal_codes from anon, authenticated;
grant select, insert, delete on public.portal_codes to anon, authenticated;
drop policy if exists portal_codes_code on public.portal_codes;
create policy portal_codes_code on public.portal_codes
  for all to anon, authenticated
  using ((select public.has_access())) with check ((select public.has_access()));

-- Bij welke portaalcode hoort dit verzoek? De pagina stuurt de code mee als header x-portal-code. Geen of een onbekende code: null.
create or replace function public.portal_who()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select c.id from public.portal_codes c
  where c.code_hash = encode(sha256(convert_to(coalesce(
    nullif(current_setting('request.headers', true), '')::json ->> 'x-portal-code', ''), 'UTF8')), 'hex');
$$;
revoke all on function public.portal_who() from public, anon, authenticated;

-- De eerste versie had een tabel waarin het team per taak aanvinkte wat zichtbaar was. Die is vervangen door "intern" op de taak.
drop table if exists public.portal_items;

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
  code_id    uuid references public.portal_codes (id) on delete set null,  -- blijft staan als de code wordt ingetrokken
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

-- Het team vult deze tabel in het sprintbord onder Beheer.
alter table public.portal_posts enable row level security;
grant select, insert, update, delete on public.portal_posts to anon, authenticated;

drop policy if exists portal_posts_code on public.portal_posts;
create policy portal_posts_code on public.portal_posts
  for all to anon, authenticated
  using ((select public.has_access())) with check ((select public.has_access()));

-- De inhoud van het portaal. Alles wat hier niet staat, kan de klant niet opvragen.
-- Taken horen bij een bestaande sprint (de blokken van de userflows vallen daardoor af) en staan niet op intern.
-- Van de onderdelen gaan alleen de aantallen mee, niet de tekst.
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
        'id', s.id, 'label', s.label, 'title', s.title, 'start', s.start_date, 'end', s.end_date, 'open', s.portaal_open
      ) || case when s.portaal_open then jsonb_build_object(
        'doel', s.doel, 'klaar', s.klaar, 'uitleg', s.uitleg, 'gebouwd', s.gebouwd, 'feedback', s.feedback
      ) else '{}'::jsonb end order by s.start_date)
      from public.sprints s), '[]'::jsonb),
    'tasks', coalesce((
      select jsonb_agg(jsonb_build_object(
        'sprint', t.sprint, 'title', t.title, 'track', t.track, 'status', t.status,
        'subs', case when jsonb_typeof(t.subs) = 'array' then jsonb_array_length(t.subs) else 0 end,
        'subs_done', case when jsonb_typeof(t.subs) = 'array'
          then (select count(*) from jsonb_array_elements(t.subs) x where x ->> 'd' = 'true') else 0 end
      ) order by t.sort_order, t.title)
      from public.tasks t
      join public.sprints s on s.id = t.sprint
      where s.portaal_open and not t.intern), '[]'::jsonb),
    'events', coalesce((
      select jsonb_agg(jsonb_build_object('day', e.day, 'kind', e.kind, 'title', e.title, 'detail', e.detail) order by e.day)
      from public.events e
      where exists (select 1 from public.sprints s where s.portaal_open and e.day between s.start_date and s.end_date)), '[]'::jsonb),
    'posts', coalesce((
      select jsonb_agg(jsonb_build_object(
        'kind', p.kind, 'title', p.title, 'body', p.body, 'url', p.url, 'created_at', p.created_at
      ) order by p.created_at desc)
      from public.portal_posts p where p.kind <> 'vraag' and p.shown), '[]'::jsonb),
    'vragen', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id, 'title', p.title, 'body', p.body, 'due', p.due, 'created_at', p.created_at,
        'answers', coalesce((
          select jsonb_agg(jsonb_build_object('name', f.name, 'body', f.body, 'created_at', f.created_at, 'mine', coalesce(f.code_id = (select public.portal_who()), false)) order by f.created_at)
          from public.portal_feedback f where f.ref = p.id), '[]'::jsonb)
      ) order by p.due nulls last, p.created_at)
      from public.portal_posts p where p.kind = 'vraag' and p.shown), '[]'::jsonb)
  );
$$;
revoke all on function public.portal_data() from public, anon, authenticated;

-- Feedback sturen. Alleen met een geldige portaalcode; een vraag moet bestaan en zichtbaar zijn.
create or replace function public.portal_feedback_send(p_ref text, p_body text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  who uuid := public.portal_who();
begin
  if who is null then
    raise exception 'geen toegang' using errcode = '42501';
  end if;
  if p_ref <> '' and not exists (select 1 from public.portal_posts p where p.id = p_ref and p.kind = 'vraag' and p.shown) then
    raise exception 'onbekende vraag' using errcode = '22023';
  end if;
  insert into public.portal_feedback (code_id, name, ref, body)
  select c.id, c.name, coalesce(p_ref, ''), btrim(p_body) from public.portal_codes c where c.id = who;
end;
$$;
revoke all on function public.portal_feedback_send(text, text) from public, anon, authenticated;
grant execute on function public.portal_feedback_send(text, text) to anon, authenticated;

-- Voor de klant: alleen met een geldige portaalcode. Anders komt er niets terug.
create or replace function public.portal_overview()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object('name', c.name) || public.portal_data()
  from public.portal_codes c
  where c.id = public.portal_who();
$$;
revoke all on function public.portal_overview() from public, anon, authenticated;
grant execute on function public.portal_overview() to anon, authenticated;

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

-- Iemand toegang geven: open Beheer in het sprintbord, vul bij "Toegang voor DNLS" een naam in en stuur de link door die je krijgt.
-- Zonder die pagina kan het ook hier. Kies een lange, willekeurige code; er zit geen rem op het aantal pogingen.
--   insert into public.portal_codes (name, code_hash)
--   values ('Voornaam', encode(sha256(convert_to('LANGE-WILLEKEURIGE-CODE', 'UTF8')), 'hex'));
-- Toegang intrekken: verwijder de rij uit portal_codes (of klik op Intrekken in het beheer). Eerdere feedback blijft staan.
