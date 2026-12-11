begin;
create function pg_temp.ok(v boolean,m text) returns void language plpgsql as $$begin if v is distinct from true then raise exception 'FAILED: %',m;end if;end$$;
do $$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); p uuid; old raft.weeks; cur raft.weeks; w raft.weeks;
 z text; boundary timestamptz; shot raft.checkins; last_meal timestamptz; id uuid; e boolean;
 day int; i int; result jsonb; token text; lock_user uuid; hours double precision;
begin
 -- Select a zone in which today's midnight is inside the six-hour upload grace.
 select name,((now() at time zone name)::date)::timestamp at time zone name into z,boundary from pg_timezone_names where now()-(((now() at time zone name)::date)::timestamp at time zone name) between interval '1 hour' and interval '4 hours' limit 1;
 day:=extract(dow from boundary at time zone z);
 insert into auth.users(id) values(a),(b);insert into raft.users(id,name,tz) values(a,'River',z),(b,'Brook',z);
 insert into public.raft_pairs(pet_name,rock,zone,dow,status,created_at,last_fed) values('Pip',1,z,day,'active',boundary-interval '16 days',boundary-interval '3 days') returning public.raft_pairs.id into p;
 insert into raft.members(pair_id,user_id,goal,inviter,joined_at) values(p,a,2,true,boundary-interval '16 days'),(p,b,2,false,boundary-interval '16 days');
 perform public.raft_billing(a,'trial',now()+interval '7 days',now());
 cur:=raft.ensure_week(p);select * into old from raft.weeks where pair_id=p and ends=boundary;
 perform pg_temp.ok(cur.starts=boundary and old.closed_at is null,'old week eligible through six-hour grace');
 for i in 1..2 loop
 shot:=raft.count_checkin(a,p,jsonb_build_object('id',gen_random_uuid(),'zone',z,'capturedAt',boundary-make_interval(days=>i)+interval '1 minute'));
 shot:=raft.count_checkin(b,p,jsonb_build_object('id',gen_random_uuid(),'zone',z,'capturedAt',boundary-make_interval(days=>i)+interval '1 minute'));
 end loop;
 perform pg_temp.ok((select together from raft.weeks where raft.weeks.id=old.id),'late captures can complete previous week');
 perform pg_temp.ok((select together_weeks=1 from public.raft_pairs where public.raft_pairs.id=p),'late completion awarded');
 perform raft.close_week(old.id,boundary+interval '6 hours');
 perform pg_temp.ok((select closed_at is not null from raft.weeks where raft.weeks.id=old.id),'week closes after grace');
 begin perform raft.count_checkin(a,p,jsonb_build_object('id',gen_random_uuid(),'zone',z,'capturedAt',boundary-interval '1 hour'));e:=false;exception when raise_exception then e:=true;end;perform pg_temp.ok(e,'closed week rejects uploads');
 perform raft.close_week(old.id,now()+interval '1 day');perform pg_temp.ok((select together_weeks=1 from public.raft_pairs where public.raft_pairs.id=p),'close retries never double award');
 -- Different local dates count even inside the same pair-zone date.
 shot:=raft.count_checkin(a,p,jsonb_build_object('id',gen_random_uuid(),'zone','Pacific/Honolulu','capturedAt',now()-interval '20 minutes'));
 shot:=raft.count_checkin(a,p,jsonb_build_object('id',gen_random_uuid(),'zone','Pacific/Kiritimati','capturedAt',now()));
 perform pg_temp.ok(shot.counted,'local day differs across date line');
 -- An uncompleted, closed week breaks only the streak.
 update raft.members set next_goal=5 where pair_id=p and user_id=a;
 update public.raft_pairs set next_zone='Europe/Paris',next_dow=6 where public.raft_pairs.id=p;
 w:=raft.ensure_week(p,cur.ends+interval '7 hours');
 perform pg_temp.ok((select streak=0 and together_weeks=1 and zone='Europe/Paris' and dow=6 from public.raft_pairs where public.raft_pairs.id=p),'new calendar, streak only resets');
 perform pg_temp.ok((w.goals->>a::text)::int=5,'next goal effective in next week');
 -- Direct time-parameter checks isolate fractional hunger and a paused closed week.
 delete from raft.pauses where pair_id=p;
 update public.raft_pairs set last_fed=now()-interval '48 hours',waiting_for=null where public.raft_pairs.id=p;
 select (raft.pet_state_for(p)->>'hunger')::numeric into hours;perform pg_temp.ok(hours between 33 and 34,'normal drain');
 insert into raft.pauses(pair_id,requester,accepted_by,starts,ends,duration) values(p,a,b,now()-interval '48 hours',now()+interval '5 days',1);
 select (raft.pet_state_for(p)->>'hunger')::numeric into hours;perform pg_temp.ok(hours between 83 and 84,'quarter-speed drain');
 update raft.weeks set paused=true where raft.weeks.id=w.id;
 update raft.weeks set closed_at=null where raft.weeks.id=w.id;perform raft.close_week(w.id,w.ends+interval '7 hours');perform pg_temp.ok((select together_weeks=1 from public.raft_pairs where public.raft_pairs.id=p),'pause preserves earned weeks');
 -- Prior four paused weeks in the rolling window reject a fifth.
 delete from raft.pauses where pair_id=p;
 insert into raft.pauses(pair_id,requester,accepted_by,starts,ends,duration) values(p,a,b,now()-interval '42 days',now()-interval '28 days',2),(p,b,a,now()-interval '21 days',now()-interval '7 days',2);
 begin perform public.raft_action(a,'request-pause','{"duration":1}');e:=false;exception when raise_exception then e:=true;end;
 perform pg_temp.ok(e,'rolling pause cap');
 perform pg_temp.ok(not has_function_privilege('authenticated','public.raft_action(uuid,text,jsonb)','EXECUTE') and not has_function_privilege('anon','public.raft_billing(uuid,text,timestamptz,timestamptz)','EXECUTE'),'privileged endpoints isolated');
 perform pg_temp.ok(not has_table_privilege('authenticated','raft.checkins','SELECT') and not has_table_privilege('authenticated','public.raft_pairs','UPDATE'),'private domain and immutable clients');
 perform pg_temp.ok(not (select public from storage.buckets where storage.buckets.id='workouts'),'private bucket');
 -- Automatic deliveries are capped, explicit partner actions are exempt.
 delete from raft.outbox where pair_id=p;
 update raft.users set token='test' where raft.users.id=a;
 for i in 1..4 loop perform raft.notify_member(a,p,'pace','Reminder','cap-'||i);end loop;
 perform raft.notify_member(a,p,'nudge','A nudge','manual-test');
 result:=public.raft_jobs();
 perform pg_temp.ok(jsonb_array_length(result->'pushes')=3,'two scheduled alerts plus direct nudge');
 perform pg_temp.ok(jsonb_array_length(public.raft_jobs()->'pushes')=0,'jobs leased on pickup');
end $$;
rollback;
