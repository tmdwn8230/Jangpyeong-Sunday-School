create function jp_private.village_easter(y integer) returns date language plpgsql immutable set search_path='' as $$
declare a integer:=y%19;b integer:=y/100;c integer:=y%100;d integer:=b/4;e integer:=b%4;f integer:=(b+8)/25;g integer:=(b-f+1)/3;h integer:=(19*a+b-d-g+15)%30;i integer:=c/4;k integer:=c%4;l integer:=(32+2*e+2*i-h-k)%7;m integer:=(a+11*h+22*l)/451;n integer:=h+l-7*m+114;
begin return make_date(y,n/31,n%31+1);end;$$;
create function jp_private.village_advent(y integer) returns date language sql immutable set search_path='' as $$select make_date(y,11,27)+((7-extract(dow from make_date(y,11,27))::integer)%7)$$;
create function jp_private.village_baptism(y integer) returns date language sql immutable set search_path='' as $$select case when e>=make_date(y,1,7) then e+1 else e+7 end from (select make_date(y,1,2)+((7-extract(dow from make_date(y,1,2))::integer)%7) e) q$$;
revoke all on function jp_private.village_easter(integer),jp_private.village_advent(integer),jp_private.village_baptism(integer) from public,anon,authenticated;
do $m$
declare f text;
begin
 select pg_get_functiondef('jp_private.village_park(text,text,integer,uuid,date,date)'::regprocedure) into f;
 f:=replace(f,'month_no:=extract(month from today);christmas:=month_no=12;','month_no:=extract(month from today);christmas:=today>=jp_private.village_advent(extract(year from today)::integer) or today<=jp_private.village_baptism(extract(year from today)::integer);');
 f:=replace(f,'easter:=coalesce(today between cfg.easter_from and cfg.easter_until,false);','cfg.easter_from:=jp_private.village_easter(extract(year from today)::integer)-1;cfg.easter_until:=cfg.easter_from+43;easter:=today between cfg.easter_from and cfg.easter_until;');
 f:=replace(f,'if p_from is null or p_until is null or p_until<p_from or p_until-p_from>60 then raise exception ''invalid dates'' using errcode=''22023'';end if;','raise exception ''liturgical dates are automatic'' using errcode=''22023'';');
 if position('jp_private.village_advent' in f)=0 or position('cfg.easter_from+43' in f)=0 then raise exception 'patch failed';end if;
 execute f;
end;$m$;;
