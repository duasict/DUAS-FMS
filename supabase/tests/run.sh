#!/bin/sh
# Tests the cloud rules in a throwaway database.
#
#   sh supabase/tests/run.sh
#
# Uses the server in PGHOST when it is set. Otherwise it starts a temporary one,
# which needs PostgreSQL installed (set PG_BIN if it is not found).
set -e
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
export PGCLIENTENCODING=UTF8 PGUSER="${PGUSER:-postgres}"

if [ -z "$PG_BIN" ]; then
  if command -v psql >/dev/null 2>&1 && { [ -n "$PGHOST" ] || command -v initdb >/dev/null 2>&1; }; then
    PG_BIN=$(dirname "$(command -v psql)")
  else
    for dir in /usr/lib/postgresql/*/bin "/c/Program Files/PostgreSQL"/*/bin; do
      [ -d "$dir" ] && PG_BIN=$dir
    done
  fi
fi
[ -n "$PG_BIN" ] || { echo "PostgreSQL was not found. Set PG_BIN to its bin folder."; exit 1; }

if [ -z "$PGHOST" ]; then
  tmp=$(mktemp -d)
  export PGHOST=127.0.0.1 PGPORT=54999
  "$PG_BIN/initdb" -D "$tmp/data" -U "$PGUSER" -A trust -E UTF8 --no-locale >/dev/null
  trap '"$PG_BIN/pg_ctl" -D "$tmp/data" -m fast -w stop >/dev/null; rm -rf "$tmp"' EXIT
  "$PG_BIN/pg_ctl" -D "$tmp/data" -o "-p $PGPORT -c listen_addresses=$PGHOST" -l "$tmp/log" -w start >/dev/null
fi

sql() { "$PG_BIN/psql" -X -q -v ON_ERROR_STOP=1 "$@"; }

sql -d postgres -c 'DROP DATABASE IF EXISTS fms_test' \
  -c 'DROP ROLE IF EXISTS anon' -c 'DROP ROLE IF EXISTS authenticated' \
  -c 'CREATE DATABASE fms_test' 2>/dev/null
export PGDATABASE=fms_test PGOPTIONS='-c client_min_messages=error'

sql -f "$here/supabase_stubs.sql"
# Everything has to be safe to run twice.
sql -f "$root/supabase/schema.sql" -f "$root/supabase/schema.sql"
sql -f "$here/dashboard_policies.sql"
for file in "$root"/supabase/migrations/*.sql; do sql -f "$file" -f "$file"; done

sql -f "$here/helpers.sql"
for file in access accounts spaces versions flights; do sql -f "$here/$file.sql" >/dev/null; done
sql -v options="$(cat "$root/shared/options.json")" -v risk="$(cat "$root/shared/risk.json")" -f "$here/options.sql" >/dev/null

sql -At -c "SELECT CASE WHEN ok THEN 'pass  ' ELSE 'FAIL  ' END || what FROM results ORDER BY n" \
  -c "SELECT count(*) FILTER (WHERE ok) || ' passed, ' || count(*) FILTER (WHERE NOT ok) || ' failed' FROM results"
[ "$(sql -At -c 'SELECT count(*) > 0 AND bool_and(ok) FROM results')" = t ]
