-- Keep an encrypted revocation token until the auth deletion worker succeeds.
create table raft.apple_grants(user_id uuid primary key references auth.users on delete cascade, encrypted_token text not null);
alter table raft.apple_grants enable row level security;
create function public.raft_apple_grant(actor uuid,ciphertext text default null) returns text language plpgsql security definer set search_path=pg_catalog,public,raft as $$
begin
 if ciphertext is not null then insert into raft.apple_grants values(actor,ciphertext) on conflict(user_id) do update set encrypted_token=excluded.encrypted_token;end if;
 return (select encrypted_token from raft.apple_grants where user_id=actor);
end $$;
revoke all on function public.raft_apple_grant(uuid,text) from public,anon,authenticated;
grant execute on function public.raft_apple_grant(uuid,text) to service_role;
