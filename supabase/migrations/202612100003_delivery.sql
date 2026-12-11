insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('workouts','workouts',false,4000000,array['image/jpeg']) on conflict(id) do nothing;
create function public.raft_billing(actor uuid,product text,expires timestamptz,observed timestamptz) returns void language plpgsql security definer set search_path=pg_catalog,public,raft as $$
begin
 if not exists(select from raft.users where id=actor) then return; end if;
 insert into raft.entitlements values(actor,product,expires,observed) on conflict(user_id) do update set product=excluded.product,expires=excluded.expires,event_at=excluded.event_at where raft.entitlements.event_at<=excluded.event_at;
 update public.raft_pairs set updated_at=clock_timestamp() where id in(select pair_id from raft.members where user_id=actor and active);
end $$;
create function public.raft_maintenance() returns void language plpgsql security definer set search_path=pg_catalog,public,raft as $$
declare pair public.raft_pairs; m record; w raft.weeks; state jsonb; remain int;
begin
 for pair in select * from public.raft_pairs where status<>'resting' order by id for update skip locked loop
 w:=raft.ensure_week(pair.id);
 if w.paused or not raft.paid(pair.id) then continue; end if;
 state:=raft.pet_state_for(pair.id);
 for m in select m1.*,u.obstacle from raft.members m1 join raft.users u on u.id=m1.user_id where m1.pair_id=pair.id and m1.active loop
 remain:=m.goal-coalesce((raft.counts(w.id)->>m.user_id::text)::int,0);
 if pair.waiting_notifications and pair.waiting_for=m.user_id and pair.waiting_since<=now()-interval '1 day' and remain>0 then
 perform raft.notify_member(m.user_id,pair.id,'waiting',format('%s is waiting on the rock for you. %s more this week.',pair.pet_name,remain),'wait:'||pair.id||pair.waiting_since||m.user_id);
 end if;
 if pair.last_fed<=now()-interval '48 hours' and (state->>'hunger')::numeric<=33.34 then
 perform raft.notify_member(m.user_id,pair.id,'hunger',pair.pet_name||'’s belly is rumbling.','hunger:'||pair.id||pair.last_fed||m.user_id); end if;
 if remain>0 and w.ends-now() between interval '1 day' and interval '2 days' then
 perform raft.notify_member(m.user_id,pair.id,'pace',format('Two days left. %s believes in you.%s',pair.pet_name,case when m.obstacle='Too busy' then ' A short session counts.' when m.obstacle='Travel' then ' Wherever you are today.' else '' end),'pace:'||w.id||m.user_id); end if;
 end loop;
 end loop;
 insert into raft.garbage(path) select name from storage.objects o where bucket_id='workouts' and created_at<now()-interval '1 day' and not exists(select from raft.checkins c where c.photo_path=o.name) on conflict do nothing;
end $$;
create function public.raft_jobs() returns jsonb language plpgsql security definer set search_path=pg_catalog,public,raft as $$
declare jobs jsonb:='[]'; j record; day_start timestamptz; automatic boolean; n int;
begin
 for j in select o.*,u.tz,u.token,u.notifications from raft.outbox o join raft.users u on u.id=o.user_id where sent_at is null and (claimed_at is null or claimed_at<now()-interval '10 minutes') order by created_at,id limit 60 for update of o skip locked loop
 automatic:=j.kind not in ('nudge','checkin','joined','pause','refresh'); day_start:=((now() at time zone j.tz)::date)::timestamp at time zone j.tz;
 perform pg_advisory_xact_lock(hashtextextended('push'||j.user_id,0));
 select count(*) into n from raft.outbox where user_id=j.user_id and kind not in ('nudge','checkin','joined','pause','refresh') and (sent_at>=day_start or claimed_at>=day_start) and id<>j.id;
 if j.created_at<now()-interval '24 hours' or (automatic and n>=2) or (not j.notifications and j.kind not in ('refresh','checkin','joined','together','stage_up')) or j.token is null then
 delete from raft.outbox where id=j.id; continue;
 end if;
 update raft.outbox set claimed_at=now() where id=j.id;
 jobs:=jobs||jsonb_build_array(jsonb_build_object('id',j.id,'user',j.user_id,'token',j.token,'message',j.message,'kind',case when j.notifications then j.kind else 'refresh' end,'photo',case when j.notifications then j.photo end,'pair',j.pair_id)); end loop;
 return jsonb_build_object('pushes',jobs,'files',coalesce((select jsonb_agg(path) from (select path from raft.garbage limit 100) g),'[]'),'users',coalesce((select jsonb_agg(id) from (select id from raft.delete_users limit 50) d),'[]'));
end $$;
create function public.raft_ack(kind text,value text) returns void language plpgsql security definer set search_path=pg_catalog,public,raft as $$
begin
 case kind when 'push' then update raft.outbox set sent_at=now() where id=value::uuid;
 when 'file' then delete from raft.garbage where path=value;
 when 'user' then delete from raft.delete_users where id=value::uuid;
 else raise exception 'Unknown job'; end case;
end $$;
revoke all on function public.raft_billing(uuid,text,timestamptz,timestamptz),public.raft_maintenance(),public.raft_jobs(),public.raft_ack(text,text) from public,anon,authenticated;
grant execute on function public.raft_billing(uuid,text,timestamptz,timestamptz),public.raft_maintenance(),public.raft_jobs(),public.raft_ack(text,text) to service_role;
