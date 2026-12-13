-- Apparel: fan requests, parent size saves, parent view with products
create table if not exists fan_requests(
 id uuid primary key default gen_random_uuid(),
 team_id uuid not null references teams(id) on delete cascade,
 player_id text not null,
 parent_email text not null,
 items jsonb not null,
 total numeric not null default 0,
 status text not null default 'new' check (status in ('new','added','declined')),
 created_at timestamptz not null default now());
alter table fan_requests enable row level security;
drop policy if exists fan_staff on fan_requests;
create policy fan_staff on fan_requests for all to authenticated using(my_role()='admin' or (my_role()='coach' and team_id=my_team())) with check(my_role()='admin' or (my_role()='coach' and team_id=my_team()));
grant select,update,delete on fan_requests to authenticated;

create or replace function public.parent_owns(p_team uuid, p_pid text) returns text language plpgsql stable security definer set search_path=public,auth as $$
declare em text; ok boolean;
begin
 select lower(email) into em from auth.users where id=auth.uid() and email_confirmed_at is not null;
 if em is null then return null; end if;
 select exists(select 1 from team_data td, jsonb_array_elements(coalesce(td.data->'accounts','[]'::jsonb)) a, jsonb_array_elements(coalesce(td.data->'data'->'roster'->'players','[]'::jsonb)) p
   where td.team_id=p_team and lower(a->>'email')=em and a->>'pid'=p_pid and coalesce(a->>'status','')<>'off' and p->>'id'=p_pid) into ok;
 if ok then return em; end if;
 return null;
end $$;
revoke all on function public.parent_owns(uuid,text) from public,anon;
grant execute on function public.parent_owns(uuid,text) to authenticated;

create or replace function public.fan_submit(p_team uuid, p_pid text, p_items jsonb, p_total numeric) returns uuid language plpgsql security definer set search_path=public,auth as $$
declare em text; nid uuid;
begin
 em:=parent_owns(p_team,p_pid);
 if em is null then raise exception 'not allowed'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 or jsonb_array_length(p_items)>60 then raise exception 'bad request'; end if;
 insert into fan_requests(team_id,player_id,parent_email,items,total) values(p_team,p_pid,em,p_items,least(greatest(coalesce(p_total,0),0),100000)) returning id into nid;
 return nid;
end $$;
revoke all on function public.fan_submit(uuid,text,jsonb,numeric) from public,anon;
grant execute on function public.fan_submit(uuid,text,jsonb,numeric) to authenticated;

create or replace function public.fan_mine(p_team uuid) returns jsonb language plpgsql stable security definer set search_path=public,auth as $$
declare em text;
begin
 select lower(email) into em from auth.users where id=auth.uid() and email_confirmed_at is not null;
 if em is null then return '[]'::jsonb; end if;
 return coalesce((select jsonb_agg(jsonb_build_object('id',id,'items',items,'total',total,'status',status,'created_at',created_at) order by created_at desc) from fan_requests where team_id=p_team and parent_email=em),'[]'::jsonb);
end $$;
revoke all on function public.fan_mine(uuid) from public,anon;
grant execute on function public.fan_mine(uuid) to authenticated;

create or replace function public.parent_save(p_team uuid, p_pid text, p_patch jsonb) returns void language plpgsql security definer set search_path=public,auth as $$
declare em text; rec record; c jsonb; cs jsonb:='[]'::jsonb; clean jsonb; szj jsonb:='{}'::jsonb; szpj jsonb:='{}'::jsonb;
begin
 em:=parent_owns(p_team,p_pid);
 if em is null then raise exception 'not allowed'; end if;
 for rec in select value as v from jsonb_array_elements(coalesce(p_patch->'contacts','[]'::jsonb)) loop
  c:=rec.v;
  if jsonb_array_length(cs)<4 then
   cs:=cs||jsonb_build_array(jsonb_build_object('name',left(coalesce(c->>'name',''),120),'phone',left(coalesce(c->>'phone',''),40),'email',left(coalesce(c->>'email',''),160)));
  end if;
 end loop;
 if jsonb_typeof(p_patch->'sz')='object' then
  select coalesce(jsonb_object_agg(left(key,40),left(value,20)),'{}'::jsonb) into szj from (select key,value from jsonb_each_text(p_patch->'sz') limit 80) x;
 end if;
 if jsonb_typeof(p_patch->'szp')='object' then
  select coalesce(jsonb_object_agg(left(key,40),left(value,20)),'{}'::jsonb) into szpj from (select key,value from jsonb_each_text(p_patch->'szp') limit 80) x;
 end if;
 clean:=jsonb_build_object('jersey',left(coalesce(p_patch->>'jersey',''),20),'pant',left(coalesce(p_patch->>'pant',''),20),'hat',left(coalesce(p_patch->>'hat',''),20),'contacts',cs,'sz',szj,'szp',szpj);
 insert into parent_edits(team_id,player_id,patch,updated_at) values(p_team,p_pid,clean,now())
  on conflict(team_id,player_id) do update set patch=excluded.patch, updated_at=now();
end $$;
revoke all on function public.parent_save(uuid,text,jsonb) from public,anon;
grant execute on function public.parent_save(uuid,text,jsonb) to authenticated;

create or replace function public.parent_view() returns jsonb language plpgsql stable security definer set search_path=public,auth as $$
declare em text; r record; res jsonb:='[]'::jsonb; pids text[]; d jsonb; pl jsonb;
begin
 select lower(email) into em from auth.users where id=auth.uid() and email_confirmed_at is not null;
 if em is null then return res; end if;
 for r in select td.team_id, td.data, t.name, t.age, t.coach_name, t.phone, t.email as cemail from team_data td join teams t on t.id=td.team_id loop
  select coalesce(array_agg(a->>'pid'),'{}') into pids from jsonb_array_elements(coalesce(r.data->'accounts','[]'::jsonb)) a
   where lower(a->>'email')=em and coalesce(a->>'status','')<>'off';
  d:=r.data->'data';
  select coalesce(jsonb_agg(p),'[]'::jsonb) into pl from jsonb_array_elements(coalesce(d->'roster'->'players','[]'::jsonb)) p where p->>'id'=any(pids);
  if jsonb_array_length(pl)=0 then continue; end if;
  res:=res||jsonb_build_array(jsonb_build_object(
   'team_id',r.team_id,'name',r.name,'age',r.age,'coach',r.coach_name,'phone',r.phone,'email',r.cemail,
   'lines',coalesce((r.data->>'lines')::boolean,true),'pids',to_jsonb(pids),
   'data',jsonb_build_object(
     'budget',d->'budget',
     'schedule',d->'schedule',
     'apparel',jsonb_build_object('products',(select coalesce(jsonb_agg(case when pr->>'cat'='Fan' then pr else pr-'price' end),'[]'::jsonb) from jsonb_array_elements(coalesce(d->'apparel'->'products','[]'::jsonb)) pr where coalesce(pr->>'archived','false')<>'true')),
     'scheduler',jsonb_build_object('picks',coalesce(d->'scheduler'->'picks','{}'::jsonb),'start',d->'scheduler'->'start','end',d->'scheduler'->'end'),
     'results',coalesce(d->'results','{"tournaments":[],"games":[]}'::jsonb),
     'roster',jsonb_build_object('players',(select coalesce(jsonb_agg(case when p->>'id'=any(pids) then p || coalesce((select case when pe.updated_at > coalesce(nullif(p->>'pu','')::timestamptz,'-infinity'::timestamptz) then pe.patch else '{}'::jsonb end from parent_edits pe where pe.team_id=r.team_id and pe.player_id=p->>'id'),'{}'::jsonb) else jsonb_build_object('id',p->>'id','fee',p->'fee','first',coalesce(p->>'first',''),'last',coalesce(p->>'last',''),'number',coalesce(p->>'number',''),'contacts',(select coalesce(jsonb_agg(jsonb_build_object('name',coalesce(c->>'name',''),'phone',coalesce(c->>'phone',''),'email',coalesce(c->>'email',''))),'[]'::jsonb) from jsonb_array_elements(coalesce(p->'contacts','[]'::jsonb)) c)) end),'[]'::jsonb) from jsonb_array_elements(coalesce(d->'roster'->'players','[]'::jsonb)) p)),
     'money',jsonb_build_object('payments',(select coalesce(jsonb_agg(case when x->>'playerId'=any(pids) then x else jsonb_build_object('id',x->>'id','playerId','other','date',x->'date','method','','amount',x->'amount') end),'[]'::jsonb) from jsonb_array_elements(coalesce(d->'money'->'payments','[]'::jsonb)) x),'sponsors',coalesce(d->'money'->'sponsors','[]'::jsonb),'expenses',coalesce(d->'money'->'expenses','[]'::jsonb)))));
 end loop;
 return res;
end $$;
revoke all on function public.parent_view() from public,anon;
grant execute on function public.parent_view() to authenticated;
