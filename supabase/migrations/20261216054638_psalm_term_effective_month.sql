-- A parish responsorial psalm applies from its effective month until the next setting.
-- Existing date-specific columns remain intact for compatibility with older clients.
create table public.jp_psalm_terms(
 start_month date primary key check(start_month between date '2000-01-01' and date '2100-01-01' and extract(day from start_month)=1),
 psalm_number text check(psalm_number is null or char_length(psalm_number) between 1 and 20),
 psalm_id uuid references public.jp_psalms(id),
 revision bigint not null default 1,
 updated_by uuid not null,
 updated_at timestamptz not null default now(),
 check(psalm_id is null or psalm_number is not null)
);
create index jp_psalm_terms_psalm_id_idx on public.jp_psalm_terms(psalm_id) where psalm_id is not null;
alter table public.jp_psalm_terms enable row level security;
revoke all on public.jp_psalm_terms from public,anon,authenticated;
grant select on public.jp_psalm_terms to authenticated;
create policy jp_psalm_terms_read on public.jp_psalm_terms for select to authenticated using((select jp_private.is_member()));

create function jp_private.psalm_term_save(p_start date,p_number text,p_revision bigint)
returns bigint language plpgsql security definer set search_path='' as $$
declare actor uuid; n text:=nullif(btrim(p_number),''); oldrow public.jp_psalm_terms%rowtype; newrow public.jp_psalm_terms%rowtype; had boolean; p public.jp_psalms%rowtype; chosen uuid;
begin
 actor:=jp_private.require_active_teacher();lock table public.jp_memberships in share mode;actor:=jp_private.require_active_teacher();
 if p_start is null or p_start not between date '2000-01-01' and date '2100-01-01' or extract(day from p_start)<>1 or (n is not null and (char_length(n)>20 or n ~ '[[:cntrl:]]')) then raise exception 'invalid psalm term' using errcode='22023';end if;
 lock table public.jp_psalm_terms in share row exclusive mode;
 select * into oldrow from public.jp_psalm_terms where start_month=p_start;had:=found;
 if p_revision is distinct from (case when had then oldrow.revision else null end) then raise exception 'stale psalm term' using errcode='40001';end if;
 if n is not null then
  select * into p from public.jp_psalms where number=n;
  if found and (p.active or p.id=oldrow.psalm_id) then chosen:=p.id;
  elsif found then raise exception 'inactive psalm' using errcode='22023';end if;
 end if;
 if had and oldrow.psalm_number is not distinct from n and oldrow.psalm_id is not distinct from chosen then return oldrow.revision;end if;
 insert into public.jp_psalm_terms(start_month,psalm_number,psalm_id,updated_by) values(p_start,n,chosen,actor)
 on conflict(start_month) do update set psalm_number=excluded.psalm_number,psalm_id=excluded.psalm_id,updated_by=actor,updated_at=now(),revision=public.jp_psalm_terms.revision+1 returning * into newrow;
 insert into public.jp_hymn_audit(actor_id,entity,before_data,after_data) values(actor,'set',case when had then to_jsonb(oldrow)||'{"kind":"psalm_term"}'::jsonb end,to_jsonb(newrow)||'{"kind":"psalm_term"}'::jsonb);
 return newrow.revision;
end $$;
revoke all on function jp_private.psalm_term_save(date,text,bigint) from public,anon,authenticated;
grant execute on function jp_private.psalm_term_save(date,text,bigint) to authenticated;
create function public.jp_psalm_term_save(p_start date,p_number text,p_revision bigint)
returns bigint language sql security invoker set search_path='' as $$ select jp_private.psalm_term_save(p_start,p_number,p_revision) $$;
revoke all on function public.jp_psalm_term_save(date,text,bigint) from public,anon,authenticated;
grant execute on function public.jp_psalm_term_save(date,text,bigint) to authenticated;
