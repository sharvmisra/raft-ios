create function raft.rest_pair(p uuid) returns void language plpgsql as $$
begin
 update public.raft_pairs set status='resting',waiting_for=null,waiting_since=null,updated_at=clock_timestamp() where id=p;
 update raft.members set active=false where pair_id=p;
 delete from raft.invites where pair_id=p;
 delete from raft.outbox where pair_id=p and sent_at is null;
 perform raft.notify_member(user_id,p,'refresh','','rest:'||p||user_id) from raft.members where pair_id=p;
end $$;
create function raft.snapshot(u uuid,p uuid) returns jsonb language plpgsql as $$
declare pair public.raft_pairs; w raft.weeks; members jsonb; photos jsonb; weeks jsonb; pause jsonb; archive jsonb;
begin
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'path',c.photo_path,'capturedAt',c.captured_at,'caption',c.caption) order by c.captured_at desc),'[]') into archive
 from raft.checkins c join public.raft_pairs pp on pp.id=c.pair_id where c.user_id=u and pp.status='resting' and c.photo_path is not null;
 if p is null then return jsonb_build_object('archive',archive); end if;
 select * into strict pair from public.raft_pairs where id=p for update;
 w:=raft.ensure_week(p);
 select * into pair from public.raft_pairs where id=p;
 select jsonb_agg(jsonb_build_object('id',m.user_id,'name',a.name,'goal',m.goal,'nextGoal',m.next_goal,'count',coalesce((raft.counts(w.id)->>m.user_id::text)::int,0),'inviter',m.inviter,'lastActive',coalesce((select max(captured_at) from raft.checkins where pair_id=p and user_id=m.user_id),m.joined_at)) order by m.inviter desc) into members from raft.members m join raft.users a on a.id=m.user_id where pair_id=p;
 select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'author',c.user_id,'week',c.week_id,'path',c.photo_path,'caption',c.caption,'capturedAt',c.captured_at,'counted',c.counted,'late',c.late,'catchup',c.catchup,'emoji',coalesce(r.emoji,''),'comment',coalesce(r.comment,'')) order by c.captured_at desc),'[]') into photos from raft.checkins c left join raft.reactions r on r.checkin_id=c.id where c.pair_id=p and c.photo_path is not null and (pair.status<>'resting' or c.user_id=u);
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'starts',starts,'ends',ends,'together',together,'paused',paused,'reward',reward,'earnedStreak',earned_streak,'portrait',portrait,'closed',closed_at is not null) order by starts desc),'[]') into weeks from raft.weeks where pair_id=p;
 select jsonb_build_object('id',id,'requester',requester,'approved',accepted_by is not null,'starts',starts,'ends',ends,'duration',duration) into pause from raft.pauses where pair_id=p and ends>now() and (accepted_by is not null or starts>=now()) order by starts limit 1;
 return jsonb_build_object('archive',archive,'pair',jsonb_build_object('id',p,'name',pair.pet_name,'species',pair.species,'rock',pair.rock,'coat',pair.coat,'zone',pair.zone,'dow',pair.dow,'nextZone',pair.next_zone,'nextDow',pair.next_dow,'status',pair.status,'stage',pair.stage,'togetherWeeks',pair.together_weeks,'streak',pair.streak,'fish',(select count(*) from raft.checkins where pair_id=p and counted),'paid',raft.paid(p),'waitingFor',pair.waiting_for,'state',raft.pet_state_for(p),'members',members,'weeks',weeks,'photos',photos,'pause',pause,'afterInvite',pair.paywall_after_invite,'notifications',(select notifications from raft.users where id=u),'canNudge',not exists(select from raft.nudges n join raft.users a on a.id=n.user_id where n.user_id=u and pair_id=p and day=(now() at time zone a.tz)::date)));
end $$;
create function public.raft_action(actor uuid,command text,args jsonb default '{}') returns jsonb language plpgsql security definer set search_path=pg_catalog,public,raft as $$
declare p uuid; pair public.raft_pairs; w raft.weeks; invite raft.invites; ck raft.checkins; v uuid; peer uuid; result jsonb:='{}'; duration int; begins timestamptz; finishes timestamptz; item raft.pauses; nm text; zone text; span int; window_start timestamptz;
begin
 if actor is null then raise exception 'Please sign in'; end if;
 perform pg_advisory_xact_lock(hashtextextended(actor::text,0));
 if exists(select from raft.delete_users where id=actor) then raise exception 'Account deletion in progress'; end if;
 if command='profile' then
 nm:=left(trim(args->>'name'),40); zone:=raft.valid_zone(args->>'zone');
 if nm is null or nm='' then raise exception 'Enter your first name'; end if;
 insert into raft.users(id,name,tz,obstacle) values(actor,nm,zone,left(coalesce(args->>'obstacle',''),40))
 on conflict(id) do update set name=excluded.name,tz=excluded.tz,obstacle=excluded.obstacle;
 end if;
 if not exists(select from raft.users where id=actor) then
 if command='state' then return '{}'; end if; raise exception 'Set up your profile first'; end if;
 select pair_id into p from raft.members where user_id=actor and active;
 if p is not null then
 select * into pair from public.raft_pairs where id=p for update;
 if pair.status='resting' then p:=null; else
 select user_id into peer from raft.members where pair_id=p and user_id<>actor and active;
 w:=raft.ensure_week(p); end if;
 end if;
 if (args ? 'pairID') and args->>'pairID' is distinct from p::text then raise exception 'This pair is no longer active'; end if;
 if command in ('state','profile') then null;
 elsif command='create' then
 if p is null then
 nm:=left(trim(args->>'name'),32); if coalesce(nm,'')='' then raise exception 'Give your pup a name'; end if;
 insert into public.raft_pairs(pet_name,rock,zone,dow) values(nm,(args->>'rock')::int,raft.valid_zone(args->>'zone'),coalesce((args->>'dow')::int,1)) returning id into p;
 insert into raft.members(pair_id,user_id,goal,inviter) values(p,actor,(args->>'goal')::int,true);
 end if;
 elsif command='accept-invite' then
 select pair_id into v from raft.invites where code=args->>'code';
 if v is null then raise exception 'That invitation is no longer available'; end if;
 select * into strict pair from public.raft_pairs where id=v for update;
 select * into strict invite from raft.invites where code=args->>'code' for update;
 if invite.used_by=actor and p=v then return raft.snapshot(actor,p); end if;
 if invite.expires<=now() or invite.used_by is not null or p is not null or pair.status<>'pending' then raise exception 'That invitation is no longer available'; end if;
 select user_id into peer from raft.members where pair_id=v and active;
 if exists(select from raft.blocks where (blocker,blocked) in ((actor,peer),(peer,actor))) then raise exception 'That invitation is no longer available'; end if;
 p:=v; w:=raft.ensure_week(p); insert into raft.members(pair_id,user_id,goal,inviter) values(p,actor,(args->>'goal')::int,false);
 update raft.weeks set goals=raft.goal_map(p) where id=w.id;
 update raft.invites set used_by=actor where code=invite.code;
 update public.raft_pairs set status='active' where id=p;
 perform raft.evaluate_week(w.id);
 perform raft.notify_member(peer,p,'joined','Your partner grabbed a paw.','join:'||p);
 elsif command='delete-account' then
 if p is not null then perform raft.rest_pair(p); end if;
 insert into raft.garbage select photo_path from raft.checkins where user_id=actor and photo_path is not null on conflict do nothing;
 insert into raft.delete_users(id) values(actor) on conflict do nothing;
 delete from raft.users where id=actor; return '{}';
 elsif command='delete-archive' then
 insert into raft.garbage select c.photo_path from raft.checkins c join public.raft_pairs pp on pp.id=c.pair_id where c.user_id=actor and pp.status='resting' and c.photo_path is not null on conflict do nothing;
 update raft.checkins c set photo_path=null,caption='' from public.raft_pairs pp where c.pair_id=pp.id and c.user_id=actor and pp.status='resting';
 elsif command='device' then
 update raft.users set token=left(args->>'token',200),tz=raft.valid_zone(args->>'zone') where id=actor;
 elsif command='preferences' then update raft.users set notifications=(args->>'enabled')::boolean where id=actor;
 elsif command='photo' then
 select * into ck from raft.checkins where id=(args->>'id')::uuid and photo_path is not null;
 if ck.id is null or (ck.user_id<>actor and ck.pair_id is distinct from p) then raise exception 'Photo unavailable'; end if;
 return jsonb_build_object('path',ck.photo_path);
 elsif command='delete-photo' then
 update raft.checkins set caption='' where id=(args->>'id')::uuid and user_id=actor returning * into strict ck;
 if ck.photo_path is not null then insert into raft.garbage values(ck.photo_path) on conflict do nothing; end if;
 update raft.checkins set photo_path=null where id=ck.id;
 perform raft.notify_member(user_id,ck.pair_id,'refresh','','removed:'||ck.id||user_id) from raft.members where pair_id=ck.pair_id and active and user_id<>actor; delete from raft.reactions where checkin_id=ck.id;
 elsif p is null then raise exception 'Join a pair first';
 elsif command='create-invite' then
 if pair.status<>'pending' then raise exception 'Your partner has already joined'; end if;
 select * into invite from raft.invites where pair_id=p and used_by is null and expires>now() order by expires desc limit 1;
 if not found then insert into raft.invites(pair_id) values(p) returning * into invite; end if;
 result:=jsonb_build_object('code',invite.code);
 elsif command='submit-checkin' then ck:=raft.count_checkin(actor,p,args);
 result:=jsonb_build_object('receipt',jsonb_build_object('id',ck.id,'counted',ck.counted,'late',ck.late));
 elsif command='goal' then update raft.members set next_goal=(args->>'goal')::int where pair_id=p and user_id=actor;
 elsif command='calendar' then update public.raft_pairs set next_zone=raft.valid_zone(args->>'zone'),next_dow=(args->>'dow')::int where id=p;
 elsif command in ('react','report') then
 select * into strict ck from raft.checkins where id=(args->>'id')::uuid and pair_id=p and photo_path is not null and user_id<>actor;
 if command='report' then insert into raft.reports(checkin_id,reporter) values(ck.id,actor);
 else
 if coalesce(args->>'emoji','') not in ('','🦦','💪','❤️','👏','🐟') then raise exception 'Choose a reaction'; end if;
 insert into raft.reactions(checkin_id,user_id,emoji,comment) values(ck.id,actor,coalesce(args->>'emoji',''),left(coalesce(args->>'comment',''),120))
 on conflict(checkin_id,user_id) do update set emoji=excluded.emoji,comment=excluded.comment;
 end if;
 elsif command='nudge' then
 if peer is null then raise exception 'Invite a partner first'; end if;
 insert into raft.nudges values(p,actor,(now() at time zone (select tz from raft.users where id=actor))::date) on conflict do nothing;
 if not found then raise exception 'You already nudged today'; end if;
 perform raft.notify_member(peer,p,'nudge',pair.pet_name||' is giving you the look 👀','nudge:'||p||actor||(now() at time zone (select tz from raft.users where id=actor))::date);
 elsif command='request-pause' then
 duration:=(args->>'duration')::int; begins:=w.ends; finishes:=((begins at time zone pair.zone)+make_interval(weeks=>duration)) at time zone pair.zone;
 if peer is null or duration not in (1,2) or exists(select from raft.pauses where pair_id=p and ends>now() and (accepted_by is not null or starts>=now())) then raise exception 'A pause is unavailable'; end if;
 for span in 0..duration-1 loop
 window_start:=((begins at time zone pair.zone)+make_interval(weeks=>span-11)) at time zone pair.zone;
 if (select coalesce(sum(ceil(extract(epoch from ends-greatest(starts,window_start))/608400.0)),0) from raft.pauses where pair_id=p and accepted_by is not null and ends>window_start)+span+1>4 then raise exception 'Four paused weeks per twelve weeks'; end if;
 end loop;
 insert into raft.pauses(pair_id,requester,starts,ends,duration) values(p,actor,begins,finishes,duration);
 perform raft.notify_member(peer,p,'pause','Your partner requested a pause.','pause:'||p||clock_timestamp());
 elsif command='respond-pause' then
 select * into strict item from raft.pauses where id=(args->>'id')::uuid and pair_id=p and requester<>actor and accepted_by is null and starts>=now() for update;
 if (args->>'accept')::boolean then update raft.pauses set accepted_by=actor where id=item.id; else delete from raft.pauses where id=item.id; end if;
 elsif command in ('unpair','block') then
 if command='block' and peer is not null then insert into raft.blocks values(actor,peer) on conflict do nothing; end if;
 perform raft.rest_pair(p); insert into raft.events(user_id,pair_id,name) values(actor,p,'unpaired'); p:=null;
 else raise exception 'Unknown operation'; end if;
 if p is not null and command not in ('state','photo','profile','device') then update public.raft_pairs set updated_at=clock_timestamp() where id=p; end if;
 if command in ('accept-invite','request-pause','nudge','create-invite') then
 insert into raft.events(user_id,pair_id,name) values(actor,p,case command when 'accept-invite' then 'invite_accepted' when 'request-pause' then 'pause_requested' when 'nudge' then 'nudge_sent' else 'invite_sent' end);
 end if;
 return raft.snapshot(actor,p)||result;
end $$;
create function public.raft_invite_preview(token text) returns jsonb language sql stable security definer set search_path=pg_catalog,public,raft as $$
 select jsonb_build_object('pet',p.pet_name,'name',u.name,'rock',p.rock) from raft.invites i join public.raft_pairs p on p.id=i.pair_id join raft.members m on m.pair_id=p.id and m.inviter join raft.users u on u.id=m.user_id where i.code=$1 and i.used_by is null and i.expires>now() and p.status='pending'
$$;
create function public.raft_member(p uuid) returns boolean language sql stable security definer set search_path=pg_catalog,public,raft as $$
 select exists(select from raft.members where pair_id=p and user_id=auth.uid() and active)
$$;
alter table public.raft_pairs enable row level security;
create policy member_read on public.raft_pairs for select to authenticated using(public.raft_member(id));
revoke all on public.raft_pairs from public,anon,authenticated;
grant select on public.raft_pairs to authenticated;
revoke all on all functions in schema raft from public;
revoke all on function public.raft_action(uuid,text,jsonb),public.raft_invite_preview(text),public.raft_member(uuid) from public,anon,authenticated;
grant execute on function public.raft_action(uuid,text,jsonb),public.raft_invite_preview(text) to service_role;
grant execute on function public.raft_member(uuid) to authenticated;
do $$ declare tab text; begin for tab in select tablename from pg_tables where schemaname='raft' loop execute format('alter table raft.%I enable row level security',tab); end loop;
if exists(select from pg_publication where pubname='supabase_realtime') then alter publication supabase_realtime add table public.raft_pairs; end if; end $$;
