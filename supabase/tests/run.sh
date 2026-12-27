#!/usr/bin/env bash
# Every hub migration on a throwaway local Postgres, then v023's checks.
#   PGHOST=/tmp/pg PGPORT=5499 PGUSER=postgres supabase/tests/run.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
P="psql -v ON_ERROR_STOP=1 -q"
$P -d postgres -c "drop database if exists gold_hub_test" -c "create database gold_hub_test"
for r in anon authenticated service_role; do $P -d postgres -c "drop role if exists $r" 2>/dev/null || true; done
D="$P -d gold_hub_test"
export PGOPTIONS="-c client_min_messages=warning"
$D -f supabase/tests/local_stub.sql -f supabase/tests/ext_stub.sql -f supabase/tests/ext_stub_vault.sql >/dev/null
for f in supabase/migrations/*.sql; do echo ". $(basename $f)"; sed -E 's/^create extension.*(pg_net|pg_cron|supabase_vault|http).*;/-- &/I' "$f" | $D >/dev/null; done
$D -f supabase/migrations/20270118000000_v023_staff_permissions.sql >/dev/null # safe to run twice
$D -f supabase/tests/v023_staff_permissions_test.sql
