-- 016: uncommitted mijlpalen (nog niet toegezegd, met streepjes op het bord)
-- Veilig om opnieuw te draaien.
alter table public.milestones add column if not exists committed boolean not null default true;
