-- Applied as Supabase migration palma_retailer_evidence_integrity_v1.
ALTER TABLE public.retailer_interviews
  ADD COLUMN IF NOT EXISTS evidence_grade text NOT NULL DEFAULT 'C'
    CHECK (evidence_grade IN ('A','B','C')),
  ADD COLUMN IF NOT EXISTS document_seen boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS follow_up_permission boolean NOT NULL DEFAULT false;

ALTER TABLE public.retailer_interviews
  ADD CONSTRAINT retailer_interviews_grade_a_requires_document
  CHECK (evidence_grade <> 'A' OR document_seen = true);

CREATE UNIQUE INDEX IF NOT EXISTS counterparties_retailer_code_unique_idx
ON public.counterparties(company_id, legal_name)
WHERE kind = 'retailer' AND legal_name ~ '^RET-[0-9]{3,6}$';
