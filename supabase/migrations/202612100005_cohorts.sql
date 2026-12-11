-- Default allocation preserves the release rules until an experiment is enabled.
create table raft.experiments (name text primary key,percent int not null check(percent between 0 and 100));
alter table raft.experiments enable row level security;
insert into raft.experiments values('both_must_feed',0),('invite_first',0),('waiting_push_off',0);
create function raft.allocate_experiment(p uuid,experiment text) returns boolean language sql stable as $$
 select abs(hashtextextended(p::text||experiment,0)::numeric)%100 < percent from raft.experiments where name=experiment
$$;
create function raft.assign_experiments() returns trigger language plpgsql as $$
begin new.feeding_rule:=case when raft.allocate_experiment(new.id,'both_must_feed') then 'both' else 'either' end;
 new.paywall_after_invite:=raft.allocate_experiment(new.id,'invite_first');new.waiting_notifications:=not raft.allocate_experiment(new.id,'waiting_push_off');return new; end $$;
create trigger pair_experiments before insert on public.raft_pairs for each row execute function raft.assign_experiments();
alter table raft.weeks add column earned_streak int;
create function raft.record_week_award() returns trigger language plpgsql as $$
begin
 if new.together and not old.together then
  select 1+count(*) into new.earned_streak from raft.weeks where pair_id=new.pair_id and together and starts<new.starts and starts>coalesce((select max(starts) from raft.weeks where pair_id=new.pair_id and closed_at is not null and not together and not paused and starts<new.starts),'-infinity');
 end if;return new;
end $$;
create trigger earned_streak before update of together on raft.weeks for each row execute function raft.record_week_award();
-- Aggregate by joined cohort. Only mature pairs belong in the week-four denominator.
create view raft.retention_cohorts as
with formed as (select pair_id,max(joined_at) formed_at from raft.members group by pair_id having count(*)=2),
cohort as (select f.*, (select count(distinct user_id) from raft.checkins where pair_id=f.pair_id and counted and captured_at>=f.formed_at+interval '21 days' and captured_at<f.formed_at+interval '28 days')=2 retained from formed f where formed_at<=now()-interval '28 days')
select date_trunc('week',formed_at)::date cohort,count(*) pairs,count(*) filter(where retained) retained,avg(retained::int) retention from cohort group by 1;
create view raft.waiting_response as
with starts as (select * from raft.events where name='waiting_state_entered' and at<=now()-interval '48 hours')
select count(*) opportunities,avg(exists_response::int) response_48h from (select exists(select from raft.checkins c where c.user_id=s.user_id and c.pair_id=s.pair_id and c.counted and c.captured_at between s.at and s.at+interval '48 hours') exists_response from starts s) q;
revoke all on all functions in schema raft from public;
