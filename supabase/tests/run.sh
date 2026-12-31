#!/usr/bin/env bash
# Every hub migration on a throwaway local Postgres, then v023's checks.
#   PGHOST=/tmp/pg PGPORT=5499 PGUSER=postgres supabase/tests/run.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
P="psql -v ON_ERROR_STOP=1 -q"
$P -d postgres -c "drop database if exists gold_hub_test" -c "create database gold_hub_test"
D="$P -d gold_hub_test"
export PGOPTIONS="-c client_min_messages=warning"
sed -E 's/create role ([a-z_]+)([^;]*);/do $r$ begin create role \1\2; exception when duplicate_object then null; end $r$;/g' supabase/tests/local_stub.sql | $D >/dev/null
$D -f supabase/tests/ext_stub.sql -f supabase/tests/ext_stub_vault.sql >/dev/null
for f in supabase/migrations/*.sql; do echo ". $(basename $f)"; sed -E 's/^create extension.*(pg_net|pg_cron|supabase_vault|http).*;/-- &/I' "$f" | $D >/dev/null; done
$D -f supabase/migrations/20270118000000_v023_staff_permissions.sql >/dev/null # safe to run twice
$D -f supabase/tests/v023_staff_permissions_test.sql

$D -f supabase/migrations/20270121000000_v026_markets_pings.sql >/dev/null # safe to run twice
$D -f supabase/tests/v026_markets_pings_test.sql
