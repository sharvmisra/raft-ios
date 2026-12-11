#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="${RAFT_PG_BIN:-$(brew --prefix postgresql@17)/bin}:$PATH"
work=$(mktemp -d "${TMPDIR:-/tmp}/raft-rules.XXXXXX")
export PGHOST="$work" PGPORT=56541 PGUSER=rafttest PGDATABASE=postgres
cleanup(){ pg_ctl -D "$work/db" -m immediate -w stop >/dev/null 2>&1 || true; rm -rf "$work"; }
trap cleanup EXIT
initdb -D "$work/db" -U "$PGUSER" -A trust >/dev/null
pg_ctl -D "$work/db" -l "$work/log" -o "-k '$work' -p $PGPORT -c listen_addresses=''" -w start >/dev/null
psql -Xq -v ON_ERROR_STOP=1 -f Dev/bootstrap.sql
for f in supabase/migrations/*.sql; do
  if [[ "$f" != *schedule.sql ]]; then psql -Xq -1 -v ON_ERROR_STOP=1 -f "$f"; fi
done
for f in supabase/tests/*.sql; do psql -Xq -v ON_ERROR_STOP=1 -f "$f"; echo "Passed $f"; done
