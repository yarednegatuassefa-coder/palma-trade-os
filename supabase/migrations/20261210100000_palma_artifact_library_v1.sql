-- Palma Artifact Library v1: company-scoped, read-only, approved templates.
-- This migration is source control only. Validate on a disposable database before production apply.

CREATE TABLE public.artifact_templates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE RESTRICT,
  slug text NOT NULL CHECK (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  title text NOT NULL CHECK (length(btrim(title)) BETWEEN 3 AND 160),
  description text NOT NULL CHECK (length(btrim(description)) BETWEEN 12 AND 1000),
  artifact_type text NOT NULL CHECK (artifact_type IN (
    'checklist','interview_guide','analysis_template','workflow_brief'
  )),
  division text NOT NULL CHECK (length(btrim(division)) BETWEEN 2 AND 80),
  visibility text NOT NULL DEFAULT 'company' CHECK (visibility IN ('company','private')),
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','published','archived')),
  owner_id uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  current_version integer NOT NULL DEFAULT 1 CHECK (current_version > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (company_id, id),
  UNIQUE (company_id, slug)
);

CREATE TABLE public.artifact_template_versions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL,
  template_id uuid NOT NULL,
  version integer NOT NULL CHECK (version > 0),
  purpose text NOT NULL CHECK (length(btrim(purpose)) BETWEEN 12 AND 1200),
  content_type text NOT NULL DEFAULT 'text/plain' CHECK (content_type = 'text/plain'),
  content_text text NOT NULL CHECK (length(btrim(content_text)) BETWEEN 20 AND 20000),
  prerequisites jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(prerequisites) = 'array'),
  inputs jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(inputs) = 'array'),
  outputs jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(outputs) = 'array'),
  review_status text NOT NULL DEFAULT 'draft' CHECK (review_status IN ('draft','in_review','approved','rejected')),
  created_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (company_id, template_id, version),
  FOREIGN KEY (company_id, template_id)
    REFERENCES public.artifact_templates(company_id, id) ON DELETE RESTRICT
);

CREATE INDEX artifact_templates_catalogue_idx
  ON public.artifact_templates(company_id, status, visibility, division, artifact_type, updated_at DESC);
CREATE INDEX artifact_template_versions_latest_idx
  ON public.artifact_template_versions(company_id, template_id, version DESC);

ALTER TABLE public.artifact_templates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.artifact_template_versions ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.artifact_templates FROM anon, authenticated;
REVOKE ALL ON public.artifact_template_versions FROM anon, authenticated;
GRANT SELECT ON public.artifact_templates TO authenticated;
GRANT SELECT ON public.artifact_template_versions TO authenticated;

CREATE POLICY "active company members read company templates"
ON public.artifact_templates FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.company_memberships m
    WHERE m.company_id = artifact_templates.company_id
      AND m.user_id = (SELECT auth.uid()) AND m.active
  )
  AND (
    (visibility = 'company' AND status IN ('published','draft'))
    OR owner_id = (SELECT auth.uid())
  )
);

CREATE POLICY "members read versions of accessible templates"
ON public.artifact_template_versions FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1
    FROM public.artifact_templates t
    JOIN public.company_memberships m
      ON m.company_id = t.company_id
    WHERE t.id = artifact_template_versions.template_id
      AND t.company_id = artifact_template_versions.company_id
      AND m.user_id = (SELECT auth.uid()) AND m.active
      AND (
        (
          t.visibility = 'company' AND t.status = 'published'
          AND artifact_template_versions.version = t.current_version
          AND artifact_template_versions.review_status = 'approved'
        )
        OR (
          t.visibility = 'company' AND t.status = 'draft'
          AND artifact_template_versions.review_status IN ('draft','in_review')
        )
        OR t.owner_id = (SELECT auth.uid())
      )
  )
);

CREATE OR REPLACE FUNCTION public.prevent_artifact_template_version_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION 'Artifact template versions are immutable; create a new version instead';
END;
$$;

CREATE TRIGGER artifact_template_versions_immutable
BEFORE UPDATE OR DELETE ON public.artifact_template_versions
FOR EACH ROW EXECUTE FUNCTION public.prevent_artifact_template_version_mutation();

REVOKE ALL ON FUNCTION public.prevent_artifact_template_version_mutation() FROM PUBLIC, anon, authenticated;

-- Seed neutral working templates for each existing company. These capture evidence;
-- they do not establish legal, accounting, procurement or product-quality policy.
WITH seeds(slug,title,description,artifact_type,division,purpose,content_text,prerequisites,inputs,outputs) AS (
  VALUES
  (
    'supplier-capability-record',
    'Supplier capability record',
    'Capture a supplier identity, product capability and supporting evidence without implying approval or verified status.',
    'checklist','Trading',
    'Record supplier facts consistently so Palma can compare prospective suppliers using documented evidence.',
    'SUPPLIER CAPABILITY RECORD

Supplier legal name:
Trading name:
Registration / licence references (record only; verify independently):
Primary contact and role:
Operating location:
Products or services offered:
Production / supply capacity and the period measured:
Minimum order quantity:
Lead time:
Packaging or handling capability:
Available quality, safety or conformity documents:
Document issuer, reference and expiry (where applicable):
Site visit date and observer:
Evidence links / attachments:
Unverified claims or missing evidence:
Next verification action:
Prepared by:
Review date:

Do not mark a supplier approved or verified from this record alone. Confirm current legal, product, safety and buyer requirements independently.',
    '["A prospective supplier or producer has been identified"]'::jsonb,
    '["Supplier-provided information","Independent verification evidence","Site-visit notes"]'::jsonb,
    '["Documented supplier profile","Open verification actions"]'::jsonb
  ),
  (
    'retailer-demand-interview',
    'Retailer demand interview',
    'Separate observed purchasing evidence from stated interest, estimates and unanswered questions.',
    'interview_guide','Commercial',
    'Collect comparable retailer demand evidence without treating an interview statement as a confirmed order.',
    'RETAILER DEMAND INTERVIEW

Retailer / outlet:
Location:
Interview date:
Interviewee role:
Product category / SKU:
Current brand or supplier:
Pack size / unit:
Observed or documented purchase frequency:
Quantity and period:
Price paid and date observed:
Evidence source (invoice, receipt, shelf observation, interview, other):
What the retailer says it would consider buying:
Conditions attached to that interest:
Current stock / replenishment pattern:
Seasonality or demand variation:
Competitor products observed:
Credit / payment expectations (record only; no credit commitment):
Delivery requirements:
Unanswered questions:
Follow-up evidence required:
Interviewer:

Evidence classification:
- OBSERVED / DOCUMENTED
- REPORTED BY INTERVIEWEE
- ESTIMATE
- NOT VERIFIED

A stated intention is not an order, purchase commitment or proof of repeat demand.',
    '["A retailer interview or direct outlet observation"]'::jsonb,
    '["Interview notes","Observed shelf or transaction evidence","Product and price references"]'::jsonb,
    '["Comparable retailer demand record","Evidence gaps and follow-up actions"]'::jsonb
  ),
  (
    'sku-landed-cost-analysis',
    'SKU landed-cost analysis',
    'Structure a per-unit cost calculation while keeping assumptions, quotes and unverified estimates distinguishable.',
    'analysis_template','Finance',
    'Estimate the cost of a saleable unit before any purchase decision, using traceable source evidence and explicit assumptions.',
    'SKU LANDED-COST ANALYSIS

Product / SKU:
Supplier:
Quote reference and date:
Currency:
Quoted unit cost:
Pack / carton configuration:
Units per case:
Minimum order quantity:
Freight quote and route:
Handling / loading / unloading:
Packaging or labelling:
Applicable duties, taxes or fees (verify current legal applicability):
Expected loss / damage / rejection assumption:
Expected saleable units:
Proposed selling price:
Other directly attributable costs:
Source and date for every input:
Assumptions:
Excluded costs:
Sensitivity cases:
Prepared by:
Reviewed by:

Calculation:
Total acquisition and directly attributable costs / expected saleable units = estimated landed cost per saleable unit.

Show source-backed figures separately from estimates. This is an analytical worksheet only; it does not approve procurement, create a purchase order, authorise payment or determine tax treatment.',
    '["Comparable supplier quotation","Route-specific transport quotation","Documented pack configuration"]'::jsonb,
    '["Supplier quote","Freight and handling quotes","Applicable charges verified by a qualified source","Saleable-unit assumptions"]'::jsonb,
    '["Estimated landed cost per saleable unit","Assumption register","Sensitivity analysis"]'::jsonb
  ),
  (
    'commercial-pilot-review',
    'Commercial pilot review',
    'Review a small commercial validation exercise against evidence, operational feasibility and unresolved risks.',
    'workflow_brief','Corporate',
    'Make a documented go, revise or stop recommendation after a bounded pilot; the review itself is not an approval to spend.',
    'COMMERCIAL PILOT REVIEW

Pilot name and objective:
Business hypothesis:
Customer / buyer segment:
Product or service:
Pilot scope and dates:
Budget envelope already approved (reference only):
Evidence collected:
Customer commitments (attach written evidence; distinguish interest from orders):
Supplier capability and verification status:
Unit economics and calculation source:
Delivery / operational constraints:
Regulatory and licensing questions requiring qualified review:
Quality, safety and rejection risks:
Working-capital timing:
Dependencies:
What failed or remains unknown:
Results against the original hypothesis:
Recommendation: GO / REVISE / STOP
Reasoning and supporting evidence:
Conditions that must be satisfied before any next-stage commitment:
Prepared by:
Independent reviewer:
Decision-maker and decision reference:

This record is a decision-support document. It does not grant delegated authority, approve a purchase, change a budget or replace legal, accounting or technical review.',
    '["A bounded pilot has been defined and completed or paused"]'::jsonb,
    '["Pilot objective and scope","Evidence register","Cost and delivery records","Risk and issue log"]'::jsonb,
    '["Evidence-based pilot review","Documented recommendation","Outstanding decision conditions"]'::jsonb
  )
),
inserted AS (
  INSERT INTO public.artifact_templates
    (company_id,slug,title,description,artifact_type,division,visibility,status,current_version)
  SELECT c.id,s.slug,s.title,s.description,s.artifact_type,s.division,'company','draft',1
  FROM public.companies c CROSS JOIN seeds s
  ON CONFLICT (company_id,slug) DO NOTHING
  RETURNING id,company_id,slug
)
INSERT INTO public.artifact_template_versions
  (company_id,template_id,version,purpose,content_type,content_text,prerequisites,inputs,outputs,review_status)
SELECT t.company_id,t.id,1,s.purpose,'text/plain',s.content_text,s.prerequisites,s.inputs,s.outputs,'in_review'
FROM inserted t
JOIN seeds s ON s.slug=t.slug
ON CONFLICT (company_id,template_id,version) DO NOTHING;
