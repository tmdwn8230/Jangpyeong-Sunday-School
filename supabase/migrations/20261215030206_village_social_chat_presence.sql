create table jp_private.village_social_presence (
 user_id uuid primary key references auth.users(id) on delete cascade,
 session_id uuid not null,
 scene text not null check(scene in ('plaza','church','class','game','shop','garden','pet','room','notice','other')),
 label text not null,
 seen_at timestamptz not null,
 joined_at timestamptz not null
);
create table jp_private.village_social_messages (
 id bigint generated always as identity primary key,
 author_id uuid references auth.users(id) on delete set null,
 author_label text not null,
 scope text not null check(scope in ('all','plaza','church','class','game','shop','garden','pet','notice')),
 kind text not null check(kind in ('chat','join')),
 body text not null check(char_length(body) between 1 and 300),
 created_at timestamptz not null default now(),
 hidden boolean not null default false
);
create table jp_private.village_social_reports (
 message_id bigint not null references jp_private.village_social_messages(id) on delete cascade,
 reporter_id uuid not null references auth.users(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(message_id,reporter_id)
);
alter table jp_private.village_social_presence enable row level security;
alter table jp_private.village_social_messages enable row level security;
alter table jp_private.village_social_reports enable row level security;
revoke all on table jp_private.village_social_presence,jp_private.village_social_messages,jp_private.village_social_reports from public,anon,authenticated;
create index village_social_seen_idx on jp_private.village_social_presence(seen_at);
create index village_social_messages_scope_idx on jp_private.village_social_messages(scope,created_at desc);
create index village_social_messages_author_idx on jp_private.village_social_messages(author_id,created_at desc);
create function jp_private.village_social(p_action text,p_session uuid,p_scene text default null,p_scope text default 'all',p_body text default null,p_id bigint default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); member_role text; slot text; ts timestamptz:=clock_timestamp(); lbl text; cur jp_private.village_social_presence%rowtype; sc text; msg text; result jsonb; online jsonb; messages jsonb; reports jsonb; target jp_private.village_social_messages%rowtype;
begin
 if me is null or p_session is null or coalesce((select auth.jwt())->>'is_anonymous','false')<>'false' then raise exception 'not authorized' using errcode='42501'; end if;
 select m.role,m.teacher_slot into member_role,slot from public.jp_memberships m where m.user_id=me and m.active and m.role in ('student','teacher','guardian');
 if member_role is null then raise exception 'not authorized' using errcode='42501'; end if;
 perform pg_advisory_xact_lock(hashtextextended(me::text,104));
 select * into cur from jp_private.village_social_presence where user_id=me;
 if p_action='leave' then
  update jp_private.village_social_presence set seen_at=least(seen_at,ts-interval '36 seconds') where user_id=me and session_id=p_session;
  return '{}'::jsonb;
 end if;
 if p_action='pulse' then
  if p_scene is null or p_scene not in ('plaza','church','class','game','shop','garden','pet','room','notice','other') then raise exception 'invalid scene' using errcode='22023'; end if;
  if cur.user_id is not null and cur.session_id<>p_session and cur.seen_at>=ts-interval '35 seconds' then raise exception 'another session' using errcode='55000'; end if;
  select left(nullif(btrim(regexp_replace(coalesce(a.baptism_name,''),'[[:cntrl:]]','','g')),''),40) into lbl from public.jp_applications a where a.user_id=me;
  if member_role='teacher' and slot='priest' then lbl:='주임 신부님'; elsif lbl is null then lbl:=case member_role when 'teacher' then '선생님' when 'guardian' then '보호자' else '친구' end||' '||upper(substr(md5(me::text),1,4)); elsif member_role='teacher' then lbl:=lbl||' 선생님'; elsif member_role='guardian' then lbl:=lbl||' 보호자'; end if;
  if cur.user_id is null or (cur.seen_at<ts-interval '35 seconds' and cur.joined_at<ts-interval '60 seconds') then
   insert into jp_private.village_social_messages(author_id,author_label,scope,kind,body) values(me,lbl,'all','join',lbl||'님이 입장하였습니다.');
   insert into jp_private.village_social_presence(user_id,session_id,scene,label,seen_at,joined_at) values(me,p_session,p_scene,lbl,ts,ts)
   on conflict(user_id) do update set session_id=excluded.session_id,scene=excluded.scene,label=excluded.label,seen_at=excluded.seen_at,joined_at=excluded.joined_at;
  else
   update jp_private.village_social_presence set session_id=p_session,scene=p_scene,label=lbl,seen_at=ts where user_id=me;
  end if;
  select * into cur from jp_private.village_social_presence where user_id=me;
 elsif cur.user_id is null or cur.session_id<>p_session or cur.seen_at<ts-interval '35 seconds' then
  raise exception 'not in village' using errcode='55000';
 end if;
 sc:=case when p_scope='all' then 'all' when p_scope='map' and cur.scene in ('plaza','church','class','game','shop','garden','pet','notice') then cur.scene else null end;
 if sc is null then raise exception 'invalid scope' using errcode='22023'; end if;
 if p_action='send' then
  msg:=btrim(coalesce(p_body,''));
  if char_length(msg) not between 1 and 200 or msg ~ '[[:cntrl:]]' then raise exception 'invalid message' using errcode='22023'; end if;
  if msg ~* '(https?://|www[.]|[[:alnum:]._%+-]+@[[:alnum:].-]+[.][[:alpha:]]{2,}|[0-9][0-9 ()-]{7,}[0-9]|씨발|시발|ㅅㅂ|개새끼|병신|ㅂㅅ|좆|꺼져)' then raise exception 'blocked message' using errcode='22023'; end if;
  if exists(select 1 from jp_private.village_social_messages where author_id=me and kind='chat' and created_at>ts-interval '2 seconds') or (select count(*) from jp_private.village_social_messages where author_id=me and kind='chat' and created_at>ts-interval '1 minute')>=15 then raise exception 'rate limit' using errcode='54000'; end if;
  insert into jp_private.village_social_messages(author_id,author_label,scope,kind,body) values(me,cur.label,sc,'chat',msg);
 elsif p_action='report' or p_action='hide' then
  select * into target from jp_private.village_social_messages where id=p_id and kind='chat' and created_at>=ts-interval '1 day';
  if target.id is null then raise exception 'message unavailable' using errcode='22023'; end if;
  if p_action='report' then
   if target.hidden or target.scope<>sc or target.author_id=me then raise exception 'not authorized' using errcode='42501'; end if;
   if (select count(*) from jp_private.village_social_reports where reporter_id=me and created_at>=ts-interval '1 minute')>=5 then raise exception 'rate limit' using errcode='54000'; end if;
   insert into jp_private.village_social_reports(message_id,reporter_id) values(target.id,me) on conflict do nothing;
  else
   if member_role<>'teacher' then raise exception 'not authorized' using errcode='42501'; end if;
   update jp_private.village_social_messages set hidden=true where id=target.id;
  end if;
 elsif p_action not in ('pulse','read','moderate') then raise exception 'invalid action' using errcode='22023';
 end if;
 if p_action='moderate' and member_role<>'teacher' then raise exception 'not authorized' using errcode='42501'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('label',v.label,'scene',v.scene,'self',v.user_id=me) order by v.label),'[]'::jsonb) into online
 from (select p.user_id,p.label,p.scene from jp_private.village_social_presence p join public.jp_memberships m on m.user_id=p.user_id and m.active and m.role in ('student','teacher','guardian') where p.seen_at>=ts-interval '35 seconds' order by p.seen_at desc limit 200) v;
 select coalesce(jsonb_agg(jsonb_build_object('id',v.id::text,'label',v.author_label,'kind',v.kind,'body',v.body,'self',v.author_id=me) order by v.id),'[]'::jsonb) into messages
 from (select * from jp_private.village_social_messages where scope=sc and not hidden and created_at>=ts-interval '1 day' order by id desc limit 60) v;
 if p_action='moderate' then
  select coalesce(jsonb_agg(jsonb_build_object('id',v.id::text,'label',v.author_label,'body',v.body,'count',v.n,'scope',v.scope) order by v.id desc),'[]'::jsonb) into reports
  from (select m.id,m.author_label,m.body,m.scope,count(*) n from jp_private.village_social_messages m join jp_private.village_social_reports r on r.message_id=m.id where not m.hidden and m.created_at>=ts-interval '1 day' group by m.id order by m.id desc limit 50) v;
 end if;
 return jsonb_build_object('online',online,'messages',messages,'reports',coalesce(reports,'[]'::jsonb));
end; $$;
revoke all on function jp_private.village_social(text,uuid,text,text,text,bigint) from public,anon,authenticated;
grant execute on function jp_private.village_social(text,uuid,text,text,text,bigint) to authenticated;
create function public.jp_village_social(p_action text,p_session uuid,p_scene text default null,p_scope text default 'all',p_body text default null,p_id bigint default null)
returns jsonb language sql security invoker set search_path='' as $$ select jp_private.village_social(p_action,p_session,p_scene,p_scope,p_body,p_id) $$;
revoke all on function public.jp_village_social(text,uuid,text,text,text,bigint) from public,anon,authenticated;
grant execute on function public.jp_village_social(text,uuid,text,text,text,bigint) to authenticated;
