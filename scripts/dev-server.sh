#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
PG_BIN="${RAFT_PG_BIN:-$(brew --prefix postgresql@17)/bin}"
export PATH="$PG_BIN:$PATH"
data="${RAFT_DEV_DATA:-${TMPDIR:-/tmp}/raft-dev-$UID}"
mkdir -p "$data/socket"
chmod 700 "$data" "$data/socket"
port="${RAFT_DB_PORT:-56432}"
if [[ ! -s "$data/db/PG_VERSION" ]]; then
  initdb -A trust -U raftdev -D "$data/db" >/dev/null
fi
if ! pg_ctl -D "$data/db" status >/dev/null; then
  pg_ctl -D "$data/db" -l "$data/postgres.log" -o "-p $port -k '$data/socket' -c listen_addresses=''" -w start >/dev/null
fi
export PGHOST="$data/socket" PGPORT="$port" PGUSER=raftdev PGDATABASE=postgres
if [[ $(psql -Atc "select to_regclass('auth.dev_sessions') is not null") != t ]]; then
  psql -Xq -v ON_ERROR_STOP=1 -1 -f Dev/bootstrap.sql >/dev/null
fi
psql -Xqc 'create table if not exists public.dev_migrations (name text primary key)'
for migration in supabase/migrations/*.sql; do
  [[ "$migration" == *schedule.sql ]] && continue
  name=$(basename "$migration")
  if [[ $(psql -Atc "select count(*) from public.dev_migrations where name='$name'") == 0 ]]; then
    psql -Xq -1 -v ON_ERROR_STOP=1 -f "$migration" -c "insert into public.dev_migrations values ('$name')" >/dev/null
  fi
done
export SUPABASE_URL="http://127.0.0.1:${RAFT_DEV_PORT:-55431}"
export SUPABASE_ANON_KEY=raft-local
export SUPABASE_SERVICE_ROLE_KEY=$(uuidgen)
exec deno run --allow-env --allow-net --allow-read --allow-run=psql Dev/server.ts
