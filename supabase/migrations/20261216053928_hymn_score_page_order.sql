alter table public.jp_hymns
  add column score_order text[] not null default '{}',
  add column score_order_revision bigint not null default 0,
  add constraint jp_hymns_score_order_size check(cardinality(score_order)<=40);

create function jp_private.hymn_score_order_save(p_hymn uuid,p_names text[],p_revision bigint)
returns bigint language plpgsql security definer set search_path='' as $$
declare actor uuid; oldrow public.jp_hymns%rowtype; newrow public.jp_hymns%rowtype; actual text[]; requested text[];
begin
  actor:=jp_private.require_active_teacher();
  lock table public.jp_memberships in share mode;
  actor:=jp_private.require_active_teacher();
  select * into oldrow from public.jp_hymns where id=p_hymn for update;
  if not found then raise exception 'hymn missing' using errcode='22023'; end if;
  if oldrow.score_order_revision is distinct from p_revision then
    raise exception 'score order changed' using errcode='40001';
  end if;
  if p_names is null or cardinality(p_names)>40 or array_position(p_names,null) is not null
     or exists(select 1 from unnest(p_names) n where n !~ '^[0-9a-f-]{36}\.(pdf|jpg|png)$') then
    raise exception 'invalid score order' using errcode='22023';
  end if;
  select coalesce(array_agg(split_part(o.name,'/',2) order by split_part(o.name,'/',2)),'{}'::text[])
    into actual from storage.objects o
    where o.bucket_id='jp-hymn-scores' and split_part(o.name,'/',1)=p_hymn::text
      and o.name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(pdf|jpg|png)$';
  select coalesce(array_agg(n order by n),'{}'::text[]) into requested from unnest(p_names) n;
  if requested is distinct from actual then
    raise exception 'score files changed' using errcode='40001';
  end if;
  if oldrow.score_order=p_names then return oldrow.score_order_revision; end if;
  update public.jp_hymns set score_order=p_names,score_order_revision=score_order_revision+1 where id=p_hymn returning * into newrow;
  insert into public.jp_hymn_audit(actor_id,entity,before_data,after_data)
    values(actor,'hymn',to_jsonb(oldrow),to_jsonb(newrow));
  return newrow.score_order_revision;
end $$;
revoke all on function jp_private.hymn_score_order_save(uuid,text[],bigint) from public,anon,authenticated;
grant execute on function jp_private.hymn_score_order_save(uuid,text[],bigint) to authenticated;
create function public.jp_hymn_score_order_save(p_hymn uuid,p_names text[],p_revision bigint)
returns bigint language sql security invoker set search_path='' as $$
  select jp_private.hymn_score_order_save(p_hymn,p_names,p_revision)
$$;
revoke all on function public.jp_hymn_score_order_save(uuid,text[],bigint) from public,anon,authenticated;
grant execute on function public.jp_hymn_score_order_save(uuid,text[],bigint) to authenticated;
