#!/usr/bin/env bash
set -euo pipefail
psql -v ON_ERROR_STOP=1 -f tests/postgres/procurement-request-command.sql
echo "Transactional procurement-request command passed: explicit grant, actor binding, RLS/trigger enforcement, idempotency and cross-company denial."
