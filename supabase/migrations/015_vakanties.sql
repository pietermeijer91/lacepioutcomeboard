-- 015: vakanties, afwezigheid, feestdagen en schoolvakanties op het bord
-- Veilig om opnieuw te draaien. Vult ook alvast de Nederlandse feestdagen en de
-- schoolvakanties regio Midden (schooljaar 2026-2027, bron: rijksoverheid.nl) in.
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
