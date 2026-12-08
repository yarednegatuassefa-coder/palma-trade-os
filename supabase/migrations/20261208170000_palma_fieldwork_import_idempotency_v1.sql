-- Preserve stable browser-fieldwork identity and make imports safely repeatable.
-- This migration is intentionally not applied to production by this PR.
alter table public.commercial_evidence_records
  add column if not exists fieldwork_row_id text
  generated always as (metadata ->> 'fieldwork_row_id') stored;

create unique index if not exists commercial_evidence_company_fieldwork_row_uidx
  on public.commercial_evidence_records (company_id, fieldwork_row_id)
  where fieldwork_row_id is not null;

comment on column public.commercial_evidence_records.fieldwork_row_id is
  'Stable source-row identity for idempotent fieldwork imports; derived from metadata.fieldwork_row_id.';
