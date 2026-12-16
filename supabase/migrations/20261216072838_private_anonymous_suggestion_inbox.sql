
-- Anonymous-to-admin suggestion inbox. No direct table access for app clients.
create table jp_private.suggestion_posts (
 id uuid primary key default gen_random_uuid(),
 author_id uuid not null references auth.users(id) on delete cascade,
 title text not null check(char_length(btrim(title)) between 1 and 80 and title !~ '[[:cntrl:]]'),
 body text not null check(char_length(btrim(body)) between 1 and 2000),
 created_at timestamptz not null default now()
);
create index suggestion_posts_author_idx on jp_private.suggestion_posts(author_id,created_at desc,id);
create index suggestion_posts_time_idx on jp_private.suggestion_posts(created_at desc,id);
create table jp_private.suggestion_replies (
 id uuid primary key default gen_random_uuid(),
 post_id uuid not null references jp_private.suggestion_posts(id) on delete cascade,
 admin_id uuid references auth.users(id) on delete set null,
 body text not null check(char_length(btrim(body)) between 1 and 2000),
 created_at timestamptz not null default now()
);
create index suggestion_replies_post_idx on jp_private.suggestion_replies(post_id,created_at,id);
alter table jp_private.suggestion_posts enable row level security;
alter table jp_private.suggestion_replies enable row level security;
revoke all on jp_private.suggestion_posts,jp_private.suggestion_replies from public,anon,authenticated;

create function jp_private.suggestion_list(p_scope text,p_before_at timestamptz default null,p_before_id uuid default null)
returns table(id uuid,title text,body text,created_at timestamptz,replies jsonb)
language plpgsql stable security definer set search_path='' as $$
declare me uuid:=auth.uid();
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or not jp_private.is_member() or p_scope is null or p_scope not in ('mine','admin') or (p_scope='admin' and not jp_private.is_teacher()) then raise exception 'denied' using errcode='42501';end if;
 if (p_before_at is null)<>(p_before_id is null) then raise exception 'invalid page' using errcode='22023';end if;
 return query select p.id,p.title,p.body,p.created_at,coalesce((select jsonb_agg(jsonb_build_object('body',r.body,'created_at',r.created_at) order by r.created_at,r.id) from jp_private.suggestion_replies r where r.post_id=p.id),'[]'::jsonb)
 from jp_private.suggestion_posts p where (p_scope='admin' or p.author_id=me) and (p_before_at is null or (p.created_at,p.id)<(p_before_at,p_before_id)) order by p.created_at desc,p.id desc limit 50;
end $$;
create function jp_private.suggestion_send(p_title text,p_body text) returns uuid language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); n text:=btrim(p_title); b text:=btrim(p_body); post uuid;
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or not jp_private.is_member() then raise exception 'denied' using errcode='42501';end if;
 if n is null or b is null or char_length(n) not between 1 and 80 or char_length(b) not between 1 and 2000 or n ~ '[[:cntrl:]]' then raise exception 'invalid suggestion' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended(me::text,987));
 if (select count(*) from jp_private.suggestion_posts p where p.author_id=me and p.created_at>now()-interval '24 hours')>=10 then raise exception 'too many suggestions' using errcode='54000';end if;
 insert into jp_private.suggestion_posts(author_id,title,body) values(me,n,b) returning id into post;
 return post;
end $$;
create function jp_private.suggestion_reply(p_post uuid,p_body text) returns void language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid(); b text:=btrim(p_body);
begin
 if me is null or coalesce(auth.jwt()->>'is_anonymous','false')<>'false' or not jp_private.is_teacher() then raise exception 'denied' using errcode='42501';end if;
 if b is null or char_length(b) not between 1 and 2000 then raise exception 'invalid reply' using errcode='22023';end if;
 if not exists(select 1 from jp_private.suggestion_posts p where p.id=p_post) then raise exception 'suggestion missing' using errcode='22023';end if;
 insert into jp_private.suggestion_replies(post_id,admin_id,body) values(p_post,me,b);
end $$;
revoke all on function jp_private.suggestion_list(text,timestamptz,uuid),jp_private.suggestion_send(text,text),jp_private.suggestion_reply(uuid,text) from public,anon,authenticated;
grant execute on function jp_private.suggestion_list(text,timestamptz,uuid),jp_private.suggestion_send(text,text),jp_private.suggestion_reply(uuid,text) to authenticated;
create function public.jp_suggestion_list(p_scope text,p_before_at timestamptz default null,p_before_id uuid default null) returns table(id uuid,title text,body text,created_at timestamptz,replies jsonb) language sql stable security invoker set search_path='' as $$select * from jp_private.suggestion_list(p_scope,p_before_at,p_before_id)$$;
create function public.jp_suggestion_send(p_title text,p_body text) returns uuid language sql security invoker set search_path='' as $$select jp_private.suggestion_send(p_title,p_body)$$;
create function public.jp_suggestion_reply(p_post uuid,p_body text) returns void language sql security invoker set search_path='' as $$select jp_private.suggestion_reply(p_post,p_body)$$;
revoke all on function public.jp_suggestion_list(text,timestamptz,uuid),public.jp_suggestion_send(text,text),public.jp_suggestion_reply(uuid,text) from public,anon,authenticated;
grant execute on function public.jp_suggestion_list(text,timestamptz,uuid),public.jp_suggestion_send(text,text),public.jp_suggestion_reply(uuid,text) to authenticated;
