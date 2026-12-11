create extension if not exists pg_cron;
create extension if not exists pg_net with schema extensions;
select cron.schedule('raft-week-clock','*/15 * * * *','select public.raft_maintenance()');
-- These two Vault secrets are set during deployment, so migrations contain no credentials.
select cron.schedule('raft-delivery','* * * * *',$job$
 select net.http_post(url := base.decrypted_secret||'/functions/v1/dispatch',headers := jsonb_build_object('Authorization','Bearer '||key.decrypted_secret,'Content-Type','application/json'),body := '{}'::jsonb)
 from vault.decrypted_secrets base,vault.decrypted_secrets key where base.name='raft_project_url' and key.name='raft_worker_secret'
$job$);
