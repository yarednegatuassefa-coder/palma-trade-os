#!/usr/bin/env bash
set -euo pipefail

claim_sql() {
  local worker="$1"
  psql -X -v ON_ERROR_STOP=1 -Atc "
    SELECT lease_generation
    FROM public.palma_agent_claim_operation(
      'a4000000-0000-4000-8000-000000000004',
      '${worker}',
      60
    );
  "
}

tmp_a="$(mktemp)"
tmp_b="$(mktemp)"
trap 'rm -f "$tmp_a" "$tmp_b"' EXIT

set +e
claim_sql "worker-race-a" >"$tmp_a" 2>&1 &
pid_a=$!
claim_sql "worker-race-b" >"$tmp_b" 2>&1 &
pid_b=$!
wait "$pid_a"
status_a=$?
wait "$pid_b"
status_b=$?
set -e

if [[ "$status_a" -eq 0 && "$status_b" -eq 0 ]]; then
  echo "Both competing workers claimed the same operation."
  cat "$tmp_a" "$tmp_b"
  exit 1
fi

if [[ "$status_a" -ne 0 && "$status_b" -ne 0 ]]; then
  echo "Neither competing worker claimed the operation."
  cat "$tmp_a" "$tmp_b"
  exit 1
fi

psql -X -v ON_ERROR_STOP=1 <<'SQL'
DO $$
DECLARE
  v_status text;
  v_owner text;
  v_generation bigint;
  v_attempt integer;
  v_claim_events integer;
BEGIN
  SELECT status, lease_owner, lease_generation, execution_attempt
  INTO v_status, v_owner, v_generation, v_attempt
  FROM public.palma_agent_operations
  WHERE operation_id = 'a4000000-0000-4000-8000-000000000004';

  SELECT count(*) INTO v_claim_events
  FROM public.palma_agent_operation_events
  WHERE operation_id = 'a4000000-0000-4000-8000-000000000004'
    AND event_type = 'execution_claimed';

  IF v_status <> 'executing'
     OR v_owner NOT IN ('worker-race-a','worker-race-b')
     OR v_generation <> 1
     OR v_attempt <> 1
     OR v_claim_events <> 1 THEN
    RAISE EXCEPTION 'Concurrent claim invariant failed: status %, owner %, generation %, attempt %, events %',
      v_status, v_owner, v_generation, v_attempt, v_claim_events;
  END IF;
END $$;
SQL

echo "Concurrent claim invariant passed: exactly one worker acquired the lease."
