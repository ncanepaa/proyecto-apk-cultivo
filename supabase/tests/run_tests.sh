#!/usr/bin/env bash
# Recrea una base de prueba, aplica las migraciones y ejecuta las pruebas. Uso: sudo ./run_tests.sh
set -euo pipefail
D="$(cd "$(dirname "$0")/.." && pwd)"; cd "$D"
su postgres -c "dropdb --if-exists cc_test && createdb cc_test"
for f in tests/00_supabase_shim.sql migrations/*.sql tests/10_security_and_rules.sql tests/20_storage.sql tests/30_catalog_api_privileges.sql tests/31_weather_service_role_privileges.sql; do
  su postgres -c "psql -v ON_ERROR_STOP=1 -q -d cc_test -f $D/$f" 2>&1 | grep -E "NOTICE|ERROR|resultado|TODAS" || true
done

