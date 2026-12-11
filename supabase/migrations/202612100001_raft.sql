create schema if not exists raft;
revoke all on schema raft from public;
create table raft.users (
 id uuid primary key references auth.users on delete cascade, name text not null, tz text not null,
 obstacle text not null default '', notifications boolean not null default true, token text, created_at timestamptz not null default now()
);
create table public.raft_pairs (
 id uuid primary key default gen_random_uuid(), pet_name text not null, species text not null default 'otter',
 rock int not null check(rock between 0 and 2), zone text not null, dow int not null check(dow between 0 and 6),
 next_zone text, next_dow int check(next_dow between 0 and 6), status text not null default 'pending',
 last_fed timestamptz not null default now(), created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 waiting_for uuid, waiting_since timestamptz, together_weeks int not null default 0, streak int not null default 0,
 stage int not null default 1, coat int not null default 0, coat_pending boolean not null default false,
 feeding_rule text not null default 'either', waiting_notifications boolean not null default true, paywall_after_invite boolean not null default false
);
create table raft.members (
 pair_id uuid references public.raft_pairs on delete cascade, user_id uuid references raft.users on delete cascade,
 goal int not null check(goal between 2 and 7), next_goal int check(next_goal between 2 and 7),
 inviter boolean not null, joined_at timestamptz not null default now(), active boolean not null default true,
 primary key(pair_id,user_id)
);
create unique index one_live_pair on raft.members(user_id) where active;
create table raft.weeks (
 id uuid primary key default gen_random_uuid(), pair_id uuid not null references public.raft_pairs on delete cascade,
 starts timestamptz not null, ends timestamptz not null, goals jsonb not null, together boolean not null default false,
 paused boolean not null default false, reward text, portrait int, closed_at timestamptz, unique(pair_id,starts)
);
create table raft.checkins (
 id uuid primary key, pair_id uuid not null references public.raft_pairs on delete cascade, user_id uuid not null references raft.users on delete cascade,
 week_id uuid not null references raft.weeks, photo_path text, caption text not null default '', captured_at timestamptz not null,
 uploaded_at timestamptz not null default now(), local_day date not null, counted boolean not null, late boolean not null, catchup boolean not null
);
create unique index counted_day on raft.checkins(user_id,local_day) where counted;
create unique index catchup_once on raft.checkins(pair_id,user_id,week_id) where catchup;
create index weekly_checkins on raft.checkins(week_id,user_id) where counted;
create table raft.reactions(checkin_id uuid references raft.checkins on delete cascade, user_id uuid references raft.users on delete cascade,
 emoji text not null default '', comment text not null default '', primary key(checkin_id,user_id));
create table raft.entitlements(user_id uuid primary key references raft.users on delete cascade, product text not null, expires timestamptz not null, event_at timestamptz not null);
create table raft.billing_events(id text primary key, received_at timestamptz default now());
create table raft.invites(code text primary key default replace(gen_random_uuid()::text,'-',''), pair_id uuid references public.raft_pairs on delete cascade, expires timestamptz default now()+interval '7 days', used_by uuid);
create table raft.pauses(id uuid primary key default gen_random_uuid(), pair_id uuid references public.raft_pairs on delete cascade, requester uuid references raft.users on delete cascade, accepted_by uuid references raft.users on delete cascade, starts timestamptz not null, ends timestamptz not null, duration int not null check(duration in (1,2)));
create table raft.nudges(pair_id uuid references public.raft_pairs on delete cascade, user_id uuid references raft.users on delete cascade, day date, primary key(pair_id,user_id,day));
create table raft.blocks(blocker uuid references raft.users on delete cascade, blocked uuid references raft.users on delete cascade, primary key(blocker,blocked));
create table raft.reports(id uuid primary key default gen_random_uuid(), checkin_id uuid references raft.checkins on delete set null, reporter uuid references raft.users on delete set null, created_at timestamptz default now());
create table raft.outbox(id uuid primary key default gen_random_uuid(), user_id uuid references raft.users on delete cascade, pair_id uuid references public.raft_pairs on delete cascade, kind text not null, message text not null, photo text, dedup text unique, created_at timestamptz not null default now(), claimed_at timestamptz, sent_at timestamptz);
create table raft.garbage(path text primary key, created_at timestamptz default now());
create table raft.events(id bigint generated always as identity primary key, user_id uuid references raft.users on delete set null, pair_id uuid references public.raft_pairs on delete set null, name text not null, props jsonb not null default '{}', at timestamptz not null default now());
create table raft.delete_users(id uuid primary key, at timestamptz not null default now());
create function raft.valid_zone(z text) returns text language plpgsql stable as $$
begin if z is null or not exists(select from pg_timezone_names where name=z) then raise exception 'Choose a valid time zone'; end if; return z; end $$;
create function raft.week_start(t timestamptz,z text,d int) returns timestamptz language sql stable as $$
 select ((t at time zone z)::date - ((extract(dow from t at time zone z)::int-d+7)%7))::timestamp at time zone z
$$;
create function raft.stage(n int) returns int language sql immutable as $$
 select case when n>=14 then 5+(n-14)/6 when n>=9 then 4 when n>=5 then 3 when n>=2 then 2 else 1 end
$$;
create function raft.paid(p uuid) returns boolean language sql stable as $$
 select exists(select from raft.members m join raft.entitlements e on e.user_id=m.user_id where m.pair_id=p and m.active and e.expires>now())
$$;
create function raft.goal_map(p uuid) returns jsonb language sql stable as $$
 select coalesce(jsonb_object_agg(user_id::text,goal),'{}') from raft.members where pair_id=p and active
$$;
create function raft.counts(w uuid) returns jsonb language sql stable as $$
 select coalesce(jsonb_object_agg(user_id::text,n),'{}') from (select user_id,count(*) n from raft.checkins where week_id=w and counted group by user_id) q
$$;
create function raft.notify_member(u uuid,p uuid,k text,msg text,dedup_key text,photo_path text default null) returns void language sql as $$
 insert into raft.outbox(user_id,pair_id,kind,message,dedup,photo) values(u,p,k,msg,dedup_key,photo_path) on conflict(dedup) do nothing
$$;
create function raft.update_growth(p uuid) returns void language plpgsql as $$
declare n int; s int; old public.raft_pairs; new_stage int;
begin
 select * into old from public.raft_pairs where id=p for update;
 select count(*) into n from raft.weeks where pair_id=p and together;
 select count(*) into s from raft.weeks where pair_id=p and together and starts>coalesce((select max(starts) from raft.weeks where pair_id=p and closed_at is not null and not together and not paused),'-infinity');
 new_stage:=raft.stage(n);
 update public.raft_pairs set together_weeks=n,streak=s,stage=new_stage,
 coat=coat+(new_stage>old.stage and old.coat_pending)::int,
 coat_pending=case when new_stage>old.stage then false else old.coat_pending end or (s>=4 and old.streak<4),
 updated_at=clock_timestamp() where id=p;
 if new_stage>old.stage then
 update raft.weeks set portrait=new_stage where id=(select id from raft.weeks where pair_id=p and together order by starts desc limit 1);
 insert into raft.events(pair_id,name,props) values(p,'stage_up',jsonb_build_object('stage',new_stage));
 perform raft.notify_member(user_id,p,'stage_up',old.pet_name||' grew up a little. Come see.','stage:'||p||':'||new_stage||user_id) from raft.members where pair_id=p and active;
 end if;
end $$;
create function raft.close_week(w uuid,t timestamptz) returns void language plpgsql as $$
declare wk raft.weeks;
begin
 update raft.weeks set closed_at=t where id=w and closed_at is null and ends+interval '6 hours'<=t returning * into wk;
 if found then perform raft.update_growth(wk.pair_id);
 insert into raft.events(pair_id,name,props) select wk.pair_id,'week_closed',jsonb_build_object('together',wk.together,'streak',streak) from public.raft_pairs where id=wk.pair_id; end if;
end $$;
create function raft.ensure_week(p uuid,t timestamptz default now()) returns raft.weeks language plpgsql as $$
declare pair public.raft_pairs; w raft.weeks; a timestamptz; b timestamptz; prior uuid;
begin
 select * into strict pair from public.raft_pairs where id=p for update;
 select * into w from raft.weeks where pair_id=p order by starts desc limit 1;
 if w.id is null then
 a:=raft.week_start(pair.created_at,pair.zone,pair.dow);
 b:=((a at time zone pair.zone)+interval '7 days') at time zone pair.zone;
 insert into raft.weeks(pair_id,starts,ends,goals) values(p,a,b,raft.goal_map(p)) returning * into w;
 end if;
 while t>=w.ends loop
 a:=w.ends;
 update raft.members set goal=next_goal,next_goal=null where pair_id=p and next_goal is not null;
 update public.raft_pairs set zone=coalesce(next_zone,zone),dow=coalesce(next_dow,dow),next_zone=null,next_dow=null,waiting_for=null,waiting_since=null,updated_at=clock_timestamp() where id=p returning * into pair;
 b:=((raft.week_start(a,pair.zone,pair.dow) at time zone pair.zone)+interval '7 days') at time zone pair.zone;
 insert into raft.weeks(pair_id,starts,ends,goals,paused) values(p,a,b,raft.goal_map(p),exists(select from raft.pauses where pair_id=p and accepted_by is not null and starts<=a and ends>a)) returning * into w;
 end loop;
 for prior in select id from raft.weeks where pair_id=p and closed_at is null and ends+interval '6 hours'<=t order by starts loop perform raft.close_week(prior,t); end loop;
 if pair.status<>'resting' then
 update public.raft_pairs set status=case when w.paused then 'paused' when (select count(*) from raft.members where pair_id=p and active)=2 then 'active' else 'pending' end
 where id=p and ((status='paused') is distinct from w.paused); end if;
 return w;
end $$;
create function raft.evaluate_week(wid uuid) returns void language plpgsql as $$
declare w raft.weeks; pair public.raft_pairs; c jsonb; finished int; behind uuid;
begin
 select * into strict w from raft.weeks where id=wid for update;
 select * into strict pair from public.raft_pairs where id=w.pair_id for update;
 c:=raft.counts(wid);
 select count(*) filter(where coalesce((c->>key)::int,0)>=value::int),
 (min(key) filter(where coalesce((c->>key)::int,0)<value::int))::uuid into finished,behind from jsonb_each_text(w.goals);
 if finished=2 and not w.paused and not w.together then
 update raft.weeks set together=true,reward=(array['Shell','Starfish','Kelp ribbon'])[1+(pair.together_weeks%3)] where id=wid;
 perform raft.update_growth(w.pair_id);
 perform raft.notify_member(user_id,w.pair_id,'together','You did it together! A new treasure for '||pair.pet_name||'.','week:'||wid||user_id) from raft.members where pair_id=w.pair_id and active;
 end if;
 if w.ends>now() then
 behind:=case when finished=1 and not w.paused then behind end;
 if behind is distinct from pair.waiting_for then
 if pair.waiting_for is not null then insert into raft.events(user_id,pair_id,name,props) values(pair.waiting_for,w.pair_id,'waiting_state_resolved',jsonb_build_object('seconds',extract(epoch from now()-pair.waiting_since))); end if;
 if behind is not null then insert into raft.events(user_id,pair_id,name) values(behind,w.pair_id,'waiting_state_entered'); end if;
 update public.raft_pairs set waiting_for=behind,waiting_since=case when behind is not null then now() end where id=w.pair_id;
 end if;
 end if;
end $$;
create function raft.pet_state_for(p uuid,t timestamptz default now()) returns jsonb language plpgsql stable as $$
declare pair public.raft_pairs; w raft.weeks; age_hours double precision; frozen double precision; mood text;
begin
 select * into strict pair from public.raft_pairs where id=p;
 select * into w from raft.weeks where pair_id=p and starts<=t and ends>t;
 select coalesce(sum(extract(epoch from least(ends,t)-greatest(starts,pair.last_fed))/3600.0),0) into frozen from raft.pauses where pair_id=p and accepted_by is not null and starts<t and ends>pair.last_fed;
 age_hours:=greatest(0,extract(epoch from t-pair.last_fed)/3600.0-0.75*frozen);
 mood:=case when pair.status='resting' then 'resting' when w.paused then 'paused' when w.together then 'celebrating' when pair.waiting_for is not null or pair.status='pending' then 'waiting' when age_hours>=48 then 'hungry' when age_hours>=24 then 'peckish' else 'happy' end;
 return jsonb_build_object('mood',mood,'hunger',round(greatest(0,100-age_hours*100/72)::numeric,1),'lastFed',pair.last_fed);
end $$;
create function raft.count_checkin(u uuid,p uuid,args jsonb) returns raft.checkins language plpgsql as $$
declare pair public.raft_pairs; w raft.weeks; item raft.checkins; stamp timestamptz:=(args->>'capturedAt')::timestamptz; local_date date; counts boolean; retro boolean:=coalesce((args->>'catchup')::boolean,false); identity uuid:=(args->>'id')::uuid;
begin
 select * into strict pair from public.raft_pairs where id=p for update;
 select * into item from raft.checkins where id=identity;
 if found then if item.user_id<>u or item.pair_id<>p then raise exception 'Invalid check-in'; end if; return item; end if;
 if pair.status='resting' or not raft.paid(p) then raise exception 'An active pair plan is required'; end if;
 if stamp is null or stamp>now()+interval '2 minutes' or stamp<(select joined_at from raft.members where pair_id=p and user_id=u) then raise exception 'Check the capture time'; end if;
 if retro and stamp<now()-interval '24 hours' then raise exception 'Choose a workout in the last 24 hours'; end if;
 perform raft.ensure_week(p);
 select * into w from raft.weeks where pair_id=p and starts<=stamp and ends>stamp;
 if w.id is null or now()>w.ends+interval '6 hours' or w.closed_at is not null then raise exception 'The upload window for that week has closed'; end if;
 local_date:=(stamp at time zone raft.valid_zone(args->>'zone'))::date;
 counts:=not exists(select from raft.checkins where user_id=u and local_day=local_date and counted);
 if retro and exists(select from raft.checkins where pair_id=p and user_id=u and week_id=w.id and catchup) then raise exception 'The weekly catch-up has been used'; end if;
 insert into raft.checkins(id,pair_id,user_id,week_id,photo_path,caption,captured_at,local_day,counted,late,catchup)
 values(identity,p,u,w.id,p||'/'||u||'/'||identity||'.jpg',left(coalesce(args->>'caption',''),140),stamp,local_date,counts,now()-stamp>interval '6 hours',retro) returning * into item;
 if counts and (pair.feeding_rule='either' or (select count(distinct user_id) from raft.checkins where week_id=w.id and local_day=local_date and counted)=2) then
 update public.raft_pairs set last_fed=greatest(last_fed,stamp) where id=p; end if;
 perform raft.evaluate_week(w.id);
 perform raft.notify_member(user_id,p,'checkin',(select name from raft.users where id=u)||case when counts then ' checked in with '||pair.pet_name||'.' else ' shared a workout photo.' end,'photo:'||identity,item.photo_path) from raft.members where pair_id=p and user_id<>u and active;
 insert into raft.events(user_id,pair_id,name,props) values(u,p,'checkin_submitted',jsonb_build_object('counted',counts,'late',item.late));
 return item;
end $$;
