-- Shared school Mass schedule exceptions, read by both monthly tables.
create table public.jp_school_mass_schedule (
  service_date date primary key check (service_date between date '2000-01-01' and date '2100-01-01'),
  mode text not null check (mode in ('school','parish','none'))
);
alter table public.jp_school_mass_schedule enable row level security;
revoke all on public.jp_school_mass_schedule from public, anon, authenticated;
grant select, insert, update on public.jp_school_mass_schedule to authenticated;
create policy jp_school_mass_schedule_read on public.jp_school_mass_schedule for select to authenticated using ((select jp_private.is_member()));
create policy jp_school_mass_schedule_insert on public.jp_school_mass_schedule for insert to authenticated with check ((select jp_private.is_teacher()));
create policy jp_school_mass_schedule_update on public.jp_school_mass_schedule for update to authenticated using ((select jp_private.is_teacher())) with check ((select jp_private.is_teacher()));
