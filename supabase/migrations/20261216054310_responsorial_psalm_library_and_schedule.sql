-- Separate responsorial-psalm catalog: its numbering is independent of hymn numbering.
create table public.jp_psalms(
 id uuid primary key default gen_random_uuid(),
 number text not null unique check(char_length(btrim(number)) between 1 and 20),
 title text not null default '' check(char_length(title)<=120),
 season text not null default '연중' check(char_length(season) between 1 and 40),
 active boolean not null default true,
 created_by uuid not null, created_at timestamptz not null default now(),
 revision bigint not null default 1,
 score_order text[] not null default '{}' check(cardinality(score_order)<=40),
 score_order_revision bigint not null default 0
);
alter table public.jp_psalms enable row level security;
revoke all on public.jp_psalms from public,anon,authenticated;
grant select on public.jp_psalms to authenticated;
create policy jp_psalms_read on public.jp_psalms for select to authenticated using((select jp_private.is_member()));
alter table public.jp_hymn_sets add column psalm_id uuid references public.jp_psalms(id),
 add column psalm_number text check(psalm_number is null or char_length(psalm_number) between 1 and 20);
create index jp_hymn_sets_psalm_id_idx on public.jp_hymn_sets(psalm_id) where psalm_id is not null;

create function jp_private.psalm_save(p_id uuid,p_revision bigint,p_number text,p_title text,p_season text,p_active boolean)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; oldrow public.jp_psalms%rowtype; newrow public.jp_psalms%rowtype;
begin
 actor:=jp_private.require_active_teacher(); lock table public.jp_memberships in share mode; actor:=jp_private.require_active_teacher();
 if p_number is null or char_length(btrim(p_number)) not between 1 and 20 or p_number ~ '[[:cntrl:]]' then raise exception 'invalid psalm number' using errcode='22023';end if;
 if p_id is null then
  insert into public.jp_psalms(number,title,season,created_by) values(btrim(p_number),btrim(coalesce(p_title,'')),coalesce(nullif(btrim(p_season),''),'연중'),actor) returning * into newrow;
 else
  select * into oldrow from public.jp_psalms where id=p_id for update;
  if not found or oldrow.revision is distinct from p_revision then raise exception 'stale psalm' using errcode='40001';end if;
  update public.jp_psalms set number=btrim(p_number),title=btrim(coalesce(p_title,'')),season=coalesce(nullif(btrim(p_season),''),'연중'),active=p_active,revision=revision+1 where id=p_id returning * into newrow;
 end if;
 insert into public.jp_hymn_audit(actor_id,entity,before_data,after_data) values(actor,'hymn',case when p_id is not null then to_jsonb(oldrow)||'{"catalog":"psalm"}'::jsonb end,to_jsonb(newrow)||'{"catalog":"psalm"}'::jsonb);
 return newrow.id;
end $$;
revoke all on function jp_private.psalm_save(uuid,bigint,text,text,text,boolean) from public,anon,authenticated;
grant execute on function jp_private.psalm_save(uuid,bigint,text,text,text,boolean) to authenticated;
create function public.jp_psalm_save(p_id uuid,p_revision bigint,p_number text,p_title text,p_season text,p_active boolean)
returns uuid language sql security invoker set search_path='' as $$select jp_private.psalm_save(p_id,p_revision,p_number,p_title,p_season,p_active)$$;
revoke all on function public.jp_psalm_save(uuid,bigint,text,text,text,boolean) from public,anon,authenticated;
grant execute on function public.jp_psalm_save(uuid,bigint,text,text,text,boolean) to authenticated;

create function jp_private.hymn_set_with_psalm_save(p_date date,p_revision bigint,p_numbers text[],p_psalm_number text)
returns bigint language plpgsql security definer set search_path='' as $$
declare actor uuid; rev bigint; n text:=nullif(btrim(p_psalm_number),''); p public.jp_psalms%rowtype; before_row public.jp_hymn_sets%rowtype; after_row public.jp_hymn_sets%rowtype; chosen uuid;
begin
 actor:=jp_private.require_active_teacher();
 if n is not null and (char_length(n)>20 or n ~ '[[:cntrl:]]') then raise exception 'invalid psalm number' using errcode='22023';end if;
 rev:=jp_private.hymn_set_numbers_save(p_date,p_revision,p_numbers);
 select * into before_row from public.jp_hymn_sets where service_date=p_date and mass='주일학교 미사' for update;
 if n is not null then
   select * into p from public.jp_psalms where number=n;
   if found and (p.active or p.id=before_row.psalm_id) then chosen:=p.id;
   elsif found then raise exception 'inactive psalm' using errcode='22023';end if;
 end if;
 if before_row.psalm_number is distinct from n or before_row.psalm_id is distinct from chosen then
  update public.jp_hymn_sets set psalm_number=n,psalm_id=chosen where service_date=p_date and mass='주일학교 미사' returning * into after_row;
  insert into public.jp_hymn_audit(actor_id,entity,before_data,after_data) values(actor,'set',to_jsonb(before_row),to_jsonb(after_row));
 end if;
 return rev;
end $$;
revoke all on function jp_private.hymn_set_with_psalm_save(date,bigint,text[],text) from public,anon,authenticated;
grant execute on function jp_private.hymn_set_with_psalm_save(date,bigint,text[],text) to authenticated;
create function public.jp_hymn_set_with_psalm_save(p_date date,p_revision bigint,p_numbers text[],p_psalm_number text)
returns bigint language sql security invoker set search_path='' as $$select jp_private.hymn_set_with_psalm_save(p_date,p_revision,p_numbers,p_psalm_number)$$;
revoke all on function public.jp_hymn_set_with_psalm_save(date,bigint,text[],text) from public,anon,authenticated;
grant execute on function public.jp_hymn_set_with_psalm_save(date,bigint,text[],text) to authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('jp-psalm-scores','jp-psalm-scores',false,41943040,array['application/pdf','image/jpeg','image/png']);
create policy jp_psalm_score_read on storage.objects for select to authenticated using(bucket_id='jp-psalm-scores' and (select jp_private.is_member()) and exists(select 1 from public.jp_psalms p where p.id::text=(storage.foldername(name))[1]));
create policy jp_psalm_score_insert on storage.objects for insert to authenticated with check(bucket_id='jp-psalm-scores' and (select jp_private.is_teacher()) and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(pdf|jpg|png)$' and exists(select 1 from public.jp_psalms p where p.id::text=(storage.foldername(name))[1] and p.active));
create policy jp_psalm_score_delete on storage.objects for delete to authenticated using(bucket_id='jp-psalm-scores' and (select jp_private.is_teacher()) and exists(select 1 from public.jp_psalms p where p.id::text=(storage.foldername(name))[1]));

create function jp_private.psalm_score_order_save(p_hymn uuid,p_names text[],p_revision bigint)
returns bigint language plpgsql security definer set search_path='' as $$
declare actor uuid; oldrow public.jp_psalms%rowtype; newrow public.jp_psalms%rowtype; actual text[]; requested text[];
begin
 actor:=jp_private.require_active_teacher(); lock table public.jp_memberships in share mode; actor:=jp_private.require_active_teacher();
 select * into oldrow from public.jp_psalms where id=p_hymn for update;
 if not found then raise exception 'psalm missing' using errcode='22023';end if;
 if oldrow.score_order_revision is distinct from p_revision then raise exception 'score order changed' using errcode='40001';end if;
 if p_names is null or cardinality(p_names)>40 or array_position(p_names,null) is not null or exists(select 1 from unnest(p_names) n where n !~ '^[0-9a-f-]{36}\.(pdf|jpg|png)$') then raise exception 'invalid score order' using errcode='22023';end if;
 select coalesce(array_agg(split_part(o.name,'/',2) order by split_part(o.name,'/',2)),'{}'::text[]) into actual from storage.objects o where o.bucket_id='jp-psalm-scores' and split_part(o.name,'/',1)=p_hymn::text and o.name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(pdf|jpg|png)$';
 select coalesce(array_agg(n order by n),'{}'::text[]) into requested from unnest(p_names) n;
 if requested is distinct from actual then raise exception 'score files changed' using errcode='40001';end if;
 if oldrow.score_order=p_names then return oldrow.score_order_revision;end if;
 update public.jp_psalms set score_order=p_names,score_order_revision=score_order_revision+1 where id=p_hymn returning * into newrow;
 insert into public.jp_hymn_audit(actor_id,entity,before_data,after_data) values(actor,'hymn',to_jsonb(oldrow)||'{"catalog":"psalm"}'::jsonb,to_jsonb(newrow)||'{"catalog":"psalm"}'::jsonb);
 return newrow.score_order_revision;
end $$;
revoke all on function jp_private.psalm_score_order_save(uuid,text[],bigint) from public,anon,authenticated;
grant execute on function jp_private.psalm_score_order_save(uuid,text[],bigint) to authenticated;
create function public.jp_psalm_score_order_save(p_hymn uuid,p_names text[],p_revision bigint)
returns bigint language sql security invoker set search_path='' as $$select jp_private.psalm_score_order_save(p_hymn,p_names,p_revision)$$;
revoke all on function public.jp_psalm_score_order_save(uuid,text[],bigint) from public,anon,authenticated;
grant execute on function public.jp_psalm_score_order_save(uuid,text[],bigint) to authenticated;
