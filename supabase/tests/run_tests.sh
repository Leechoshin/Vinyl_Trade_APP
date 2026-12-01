#!/usr/bin/env bash
# 로컬 PostgreSQL 로 경매 규칙 테스트 실행
# 사용법: PGHOST=... PGPORT=... PGUSER=postgres ./supabase/tests/run_tests.sh
set -euo pipefail
cd "$(dirname "$0")/.."
DB=vinyl_test
dropdb --if-exists "$DB" && createdb "$DB"
psql -q -v ON_ERROR_STOP=1 -d "$DB" -f tests/00_local_supabase_stub.sql
for f in migrations/20261201000001_schema.sql migrations/20261201000002_auction_logic.sql migrations/20261201000003_security.sql; do
  psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f"
done
psql -q -v ON_ERROR_STOP=1 -d "$DB" -o /dev/null -f tests/10_auction_rules_test.sql 2>&1 | sed -E "s/^psql:[^ ]+ (NOTICE|ERROR):  //" | grep -v "^CONTEXT"
