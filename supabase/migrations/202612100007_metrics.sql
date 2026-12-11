create function public.raft_billing_metric(actor uuid,kind text) returns void language plpgsql security definer set search_path=pg_catalog,public,raft as $$
declare p uuid;
begin
 if kind not in ('trial','paid') then return; end if;
 select pair_id into p from raft.members where user_id=actor and active;
 if p is not null then
 insert into raft.billing_events(id) values(kind||':'||p) on conflict do nothing;
 if found then insert into raft.events(user_id,pair_id,name) values(actor,p,'plan_'||kind);end if;
 end if;
end $$;
revoke all on function public.raft_billing_metric(uuid,text) from public,anon,authenticated;
grant execute on function public.raft_billing_metric(uuid,text) to service_role;
create view raft.subscription_conversion as
select count(*) trials,avg(exists(select from raft.events paid where paid.pair_id=trial.pair_id and paid.name='plan_paid' and paid.at>=trial.at)::int) trial_to_paid from raft.events trial where trial.name='plan_trial';
create view raft.together_rate as
select count(*) paired_weeks,avg(together::int) together_week_rate from raft.weeks
where (select count(*) from jsonb_object_keys(goals))=2 and not paused and closed_at is not null;
create view raft.invite_completion as
with sends as (select pair_id,min(at) sent from raft.events where name='invite_sent' group by pair_id)
select count(*) invited_pairs,avg(exists(select from raft.events a where a.pair_id=s.pair_id and a.name='invite_accepted' and a.at between s.sent and s.sent+interval '72 hours')::int) joined_within_72_hours from sends s where s.sent<=now()-interval '72 hours';
