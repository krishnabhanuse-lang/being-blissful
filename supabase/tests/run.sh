#!/usr/bin/env bash
# Usage: tests/run.sh "<psql connection args>"   e.g. tests/run.sh "-h localhost -U postgres"
# Recreates database bb_test, applies the shim + all migrations, runs the security suite.
set -euo pipefail
cd "$(dirname "$0")/.."
PSQL="psql ${1:-} -v ON_ERROR_STOP=1 -q"
$PSQL -d postgres -c "drop database if exists bb_test" -c "create database bb_test"
$PSQL -d bb_test -f tests/00_supabase_shim.sql 2>&1 | grep -v -e wal_level -e HINT || true
for f in migrations/*.sql; do $PSQL -d bb_test -f "$f"; done
$PSQL -d bb_test -f tests/10_security_tests.sql | tail -n 3
