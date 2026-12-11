-- Preserve aggregate cohort membership even if one person later deletes their account.
alter table public.raft_pairs add column formed_at timestamptz, add column fourth_week_inviter boolean not null default false, add column fourth_week_invitee boolean not null default false;
update public.raft_pairs p set formed_at=q.formed from (select pair_id,max(joined_at) formed from raft.members group by pair_id having count(*)=2) q where p.id=q.pair_id;
create function raft.mark_pair_formed() returns trigger language plpgsql as $$
begin if old.status='pending' and new.status='active' and new.formed_at is null then new.formed_at:=now();end if;return new;end $$;
create trigger record_formation before update of status on public.raft_pairs for each row execute function raft.mark_pair_formed();
create function raft.mark_retained() returns trigger language plpgsql as $$
declare is_inviter boolean;
begin
 if new.counted then
 select inviter into is_inviter from raft.members where pair_id=new.pair_id and user_id=new.user_id;
 update public.raft_pairs set fourth_week_inviter=fourth_week_inviter or is_inviter,fourth_week_invitee=fourth_week_invitee or not is_inviter
 where id=new.pair_id and new.captured_at>=formed_at+interval '21 days' and new.captured_at<formed_at+interval '28 days';
 end if;return new;end $$;
create trigger record_pair_retention after insert on raft.checkins for each row execute function raft.mark_retained();
update public.raft_pairs p set fourth_week_inviter=old.a,fourth_week_invitee=old.b from
(select c.pair_id,bool_or(m.inviter) a,bool_or(not m.inviter) b from raft.checkins c join raft.members m on m.user_id=c.user_id and m.pair_id=c.pair_id join public.raft_pairs r on r.id=c.pair_id where c.counted and c.captured_at>=r.formed_at+interval '21 days' and c.captured_at<r.formed_at+interval '28 days' group by c.pair_id) old where p.id=old.pair_id;
create or replace view raft.retention_cohorts as
select date_trunc('week',formed_at)::date cohort,count(*) pairs,count(*) filter(where fourth_week_inviter and fourth_week_invitee) retained,
avg((fourth_week_inviter and fourth_week_invitee)::int) retention from public.raft_pairs where formed_at<=now()-interval '28 days' group by 1;
revoke all on all functions in schema raft from public;
