#!/usr/bin/env bash
set -euo pipefail
psql -v ON_ERROR_STOP=1 -f tests/postgres/procurement-request-command.sql
echo "Transactional procurement commands passed: create, submit, independent approve/reject, actor binding, maker-checker, idempotency, rejection reason and approval rollback atomicity."
