-- LACE PI Outcome-bord — database-schema voor Supabase
-- Uitvoeren in Supabase: SQL Editor > New query > plak dit bestand > Run.

-- Toegang: het bord vraagt een teamwachtwoord en logt dan in met één gedeeld account
-- (zie config.js en migrations/011_wachtwoord.sql). Alleen dat account kan lezen en schrijven.

-- 1. Tabellen
create table if not exists public.outcomes (
  id          text primary key,
  title       text not null default '',
  sort_order  integer not null default 0,
  krs         jsonb not null default '[]'::jsonb,   -- [{id, text, start, target, current, unit}]
  contribs    jsonb not null default '[]'::jsonb,   -- [{id, owner, text}]
  hypothesis  text not null default '',
  commitment  text not null default 'committed',     -- committed of stretch
  bv_planned  integer,
  bv_actual   integer,
  checkins    jsonb not null default '[]'::jsonb,   -- [{id, date, confidence 1-5, note, by}]
  ogsm_ref    text not null default '',             -- OGSM-hoofddoel ('' = niet gekoppeld)
  ogsm_extra  jsonb not null default '[]'::jsonb,   -- extra OGSM-doelen
  checks      jsonb not null default '{}'::jsonb,   -- outcome-check: invloed, termijn, meetbaar, capaciteit, eerstestap
  cio_ref     text not null default '',             -- CIO Office-doel ('' = niet gekoppeld)
  parked      boolean not null default false,        -- true = op de parkeerplaats voor de volgende PI
  owner       text not null default '',             -- eigenaar van de outcome (migrations/013)
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  updated_by  text
);

create table if not exists public.milestones (
  id          text primary key,
  row_ref     text not null,                         -- 'art' of het id van een outcome
  contrib_ref text not null default '',              -- id van de bijdrage (baan) binnen de outcome, '' = hele outcome
  iter        integer not null default 0 check (iter between 0 and 9),
  title       text not null default '',
  type        text not null default 'learn' check (type in ('fixed','learn','sync','release')),
  status      text not null default 'planned' check (status in ('planned','done','risk','missed')),
  learning    text not null default '',
  decision    text not null default '',              -- '', continue, adjust, stop
  depends_on  jsonb not null default '[]'::jsonb,   -- mijlpaal-id's waar deze op wacht
  committed   boolean not null default true,        -- false = uncommitted (migrations/016)
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  updated_by  text
);
create index if not exists milestones_row_ref_idx on public.milestones (row_ref);
alter table public.milestones add column if not exists contrib_ref text not null default '';
create index if not exists milestones_contrib_ref_idx on public.milestones (contrib_ref);

create table if not exists public.settings (
  id               text primary key default 'pi',
  pi_start         date not null default '2026-12-09',
  iteration_weeks  integer not null default 2 check (iteration_weeks between 1 and 4),
  pi_name          text not null default '',
  iteration_count  integer not null default 4 check (iteration_count between 2 and 6),
  ip_iteration     boolean not null default true,
  next_pi_name     text not null default '27.1',
  updated_at       timestamptz not null default now(),
  updated_by       text
);

-- 2. Toegang: iedereen met de link leest en schrijft (geen login)
grant select, insert, update, delete on public.outcomes, public.milestones, public.settings to anon, authenticated;

alter table public.outcomes   enable row level security;
alter table public.milestones enable row level security;
alter table public.settings   enable row level security;

-- (opruimen van een eventuele eerdere versie met login)
drop policy if exists "team leest en schrijft outcomes" on public.outcomes;
drop policy if exists "team leest en schrijft milestones" on public.milestones;
drop policy if exists "team leest en schrijft settings" on public.settings;
drop function if exists public.board_allowed();

drop policy if exists "open bord outcomes" on public.outcomes;
create policy "open bord outcomes" on public.outcomes
  for all to anon, authenticated using (true) with check (true);

drop policy if exists "open bord milestones" on public.milestones;
create policy "open bord milestones" on public.milestones
  for all to anon, authenticated using (true) with check (true);

drop policy if exists "open bord settings" on public.settings;
create policy "open bord settings" on public.settings
  for all to anon, authenticated using (true) with check (true);

-- 3. Live updates (Realtime) aanzetten
alter table public.outcomes   replica identity full;
alter table public.milestones replica identity full;
alter table public.settings   replica identity full;

do $$
begin
  begin alter publication supabase_realtime add table public.outcomes;   exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.milestones; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.settings;   exception when duplicate_object then null; end;
end $$;

-- 4. Planner (taken) — zie ook migrations/005_planner_taken.sql
create table if not exists public.tasks (
  id             text primary key,
  title          text not null default '',
  outcome_ref    text not null default '',            -- outcome-id, '' = Run & overig
  milestone_ref  text not null default '',            -- mijlpaal-id, '' = geen
  owner          text not null default '',
  status         text not null default 'todo' check (status in ('todo','doing','waiting','done')),
  iter           integer check (iter between 0 and 9), -- kolomindex, null = geen iteratie
  checklist      jsonb not null default '[]'::jsonb,  -- [{id, text, done}]
  notes          text not null default '',
  sort_order     double precision not null default 0,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  updated_by     text
);
create index if not exists tasks_outcome_ref_idx on public.tasks (outcome_ref);
create index if not exists tasks_milestone_ref_idx on public.tasks (milestone_ref);

grant select, insert, update, delete on public.tasks to anon, authenticated;
alter table public.tasks enable row level security;
drop policy if exists "open bord tasks" on public.tasks;
create policy "open bord tasks" on public.tasks
  for all to anon, authenticated using (true) with check (true);

alter table public.tasks replica identity full;
do $$
begin
  begin alter publication supabase_realtime add table public.tasks; exception when duplicate_object then null; end;
end $$;

-- 5. OGSM — zie ook migrations/007_ogsm.sql
create table if not exists public.ogsm (
  id          text primary key,
  kind        text not null default 'goal' check (kind in ('objective','goal','cio')),
  code        text not null default '',   -- bijv. G1
  title       text not null default '',
  strategy    text not null default '',
  measure     text not null default '',
  owner       text not null default '',   -- eigenaar, rechtsboven in het doel (migrations/012)
  color       integer not null default 1 check (color between 1 and 6),
  sort_order  double precision not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  updated_by  text
);
grant select, insert, update, delete on public.ogsm to anon, authenticated;
alter table public.ogsm enable row level security;
drop policy if exists "open bord ogsm" on public.ogsm;
create policy "open bord ogsm" on public.ogsm
  for all to anon, authenticated using (true) with check (true);
alter table public.ogsm replica identity full;
do $$
begin
  begin alter publication supabase_realtime add table public.ogsm; exception when duplicate_object then null; end;
end $$;


-- 6. Wachtwoord — zie migrations/011_wachtwoord.sql
-- Alleen het gedeelde, ingelogde account mag lezen en schrijven (geen anon meer).
do $$
declare t text;
begin
  foreach t in array array['outcomes','milestones','settings','tasks','ogsm'] loop
    execute format('revoke all on public.%I from anon', t);
    execute format('drop policy if exists "open bord %s" on public.%I', t, t);
    execute format('drop policy if exists "team %s" on public.%I', t, t);
    execute format('create policy "team %s" on public.%I for all to authenticated using (true) with check (true)', t, t);
  end loop;
end $$;

-- 7. Management Review-bord — zie migrations/014_review_bord.sql
create table if not exists public.decisions (
  id           text primary key,
  kind         text not null default 'needed' check (kind in ('needed','risk','confirmed','action')),
  title        text not null default '',
  notes        text not null default '',
  owner        text not null default '',
  due          date,
  outcome_ref  text not null default '',            -- optioneel: id van een LACE PI-outcome
  sort_order   double precision not null default 0,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  updated_by   text
);
create index if not exists decisions_outcome_ref_idx on public.decisions (outcome_ref);

revoke all on public.decisions from anon;
grant select, insert, update, delete on public.decisions to authenticated;
alter table public.decisions enable row level security;
drop policy if exists "team decisions" on public.decisions;
create policy "team decisions" on public.decisions for all to authenticated using (true) with check (true);

alter table public.decisions replica identity full;
do $$
begin
  begin alter publication supabase_realtime add table public.decisions; exception when duplicate_object then null; end;
end $$;

-- 8. Vakanties en feestdagen — zie migrations/015_vakanties.sql
create table if not exists public.absences (
  id          text primary key,
  kind        text not null default 'vakantie' check (kind in ('vakantie','afwezig','feestdag','schoolvakantie')),
  name        text not null default '',          -- naam van de persoon, of van de feestdag/vakantie
  start_date  date not null,
  end_date    date not null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  updated_by  text,
  check (end_date >= start_date)
);
create index if not exists absences_dates_idx on public.absences (start_date, end_date);

revoke all on public.absences from anon;
grant select, insert, update, delete on public.absences to authenticated;
alter table public.absences enable row level security;
drop policy if exists "team absences" on public.absences;
create policy "team absences" on public.absences for all to authenticated using (true) with check (true);

alter table public.absences replica identity full;
do $$
begin
  begin alter publication supabase_realtime add table public.absences; exception when duplicate_object then null; end;
end $$;

-- Feestdagen (doordeweeks) en schoolvakanties regio Midden 2026-2027
insert into public.absences (id, kind, name, start_date, end_date, updated_by) values
  ('fd-2026-kerst',      'feestdag', 'Kerst',              '2026-12-25', '2026-12-26', 'Claude'),
  ('fd-2027-nieuwjaar',  'feestdag', 'Nieuwjaarsdag',      '2027-01-01', '2027-01-01', 'Claude'),
  ('fd-2027-goedevr',    'feestdag', 'Goede Vrijdag',      '2027-03-26', '2027-03-26', 'Claude'),
  ('fd-2027-pasen',      'feestdag', 'Tweede Paasdag',     '2027-03-29', '2027-03-29', 'Claude'),
  ('fd-2027-koningsdag', 'feestdag', 'Koningsdag',         '2027-04-27', '2027-04-27', 'Claude'),
  ('fd-2027-bevrijding', 'feestdag', 'Bevrijdingsdag',     '2027-05-05', '2027-05-05', 'Claude'),
  ('fd-2027-hemelvaart', 'feestdag', 'Hemelvaartsdag',     '2027-05-06', '2027-05-06', 'Claude'),
  ('fd-2027-pinksteren', 'feestdag', 'Tweede Pinksterdag', '2027-05-17', '2027-05-17', 'Claude'),
  ('sv-2026-kerst',      'schoolvakantie', 'Kerstvakantie',     '2026-12-19', '2027-01-03', 'Claude'),
  ('sv-2027-voorjaar',   'schoolvakantie', 'Voorjaarsvakantie', '2027-02-20', '2027-02-28', 'Claude'),
  ('sv-2027-mei',        'schoolvakantie', 'Meivakantie',       '2027-04-24', '2027-05-02', 'Claude'),
  ('sv-2027-zomer',      'schoolvakantie', 'Zomervakantie',     '2027-07-17', '2027-08-29', 'Claude')
on conflict (id) do nothing;
