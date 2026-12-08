-- Applied to Palma-ERP-Production as 20261208140928.
create table if not exists public.commercial_zones (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.companies(id) on delete restrict,
 code text not null, name text not null, city text not null default 'Addis Ababa',
 status text not null default 'discovery' check (status in ('discovery','fieldwork','validated','inactive')),
 notes text, created_at timestamptz not null default now(), unique(company_id, code)
);
create table if not exists public.commercial_evidence_records (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.companies(id) on delete restrict,
 record_type text not null check (record_type in ('retailer_demand','supplier_verification','delivery_quote','geospatial_observation','sku_cost_model')),
 zone_id uuid references public.commercial_zones(id) on delete restrict,
 origin_zone_id uuid references public.commercial_zones(id) on delete restrict,
 destination_zone_id uuid references public.commercial_zones(id) on delete restrict,
 product_id uuid references public.products(id) on delete restrict, subject_code text,
 status text not null default 'recorded', occurred_on date not null default current_date,
 evidence_grade text not null default 'D' check (evidence_grade in ('A','B','C','D')), evidence_reference text,
 quantity numeric(16,3) not null default 0 check (quantity >= 0), unit text,
 unit_price_etb numeric(16,4) not null default 0 check (unit_price_etb >= 0),
 supplier_cost_etb numeric(16,4) not null default 0 check (supplier_cost_etb >= 0),
 freight_etb numeric(16,4) not null default 0 check (freight_etb >= 0),
 handling_etb numeric(16,4) not null default 0 check (handling_etb >= 0),
 tax_duty_etb numeric(16,4) not null default 0 check (tax_duty_etb >= 0),
 expected_loss_etb numeric(16,4) not null default 0 check (expected_loss_etb >= 0),
 payment_cost_etb numeric(16,4) not null default 0 check (payment_cost_etb >= 0),
 variable_delivery_etb numeric(16,4) not null default 0 check (variable_delivery_etb >= 0),
 load_weight_kg numeric(16,3) not null default 0 check (load_weight_kg >= 0), quote_valid_until date,
 latitude numeric(10,7), longitude numeric(10,7), metadata jsonb not null default '{}'::jsonb, notes text,
 created_by uuid not null default auth.uid() references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 constraint commercial_evidence_company_id_id_key unique(company_id,id),
 constraint commercial_evidence_zone_required check (record_type not in ('retailer_demand','supplier_verification','geospatial_observation','sku_cost_model') or zone_id is not null),
 constraint commercial_evidence_delivery_zones_required check (record_type <> 'delivery_quote' or (origin_zone_id is not null and destination_zone_id is not null)),
 constraint commercial_evidence_coordinates_pair check ((latitude is null and longitude is null) or (latitude is not null and longitude is not null)),
 constraint commercial_evidence_latitude_range check (latitude is null or latitude between -90 and 90),
 constraint commercial_evidence_longitude_range check (longitude is null or longitude between -180 and 180)
);
create index if not exists commercial_evidence_company_type_date_idx on public.commercial_evidence_records(company_id,record_type,occurred_on desc);
create index if not exists commercial_evidence_zone_type_idx on public.commercial_evidence_records(company_id,zone_id,record_type);
create index if not exists commercial_evidence_product_idx on public.commercial_evidence_records(company_id,product_id);
create table if not exists public.distribution_zone_reviews (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.companies(id) on delete restrict,
 zone_id uuid not null references public.commercial_zones(id) on delete restrict, review_period text not null,
 decision text not null check (decision in ('INSUFFICIENT EVIDENCE','GO TO NEXT VALIDATION','REVISE','STOP')),
 demand_gate_passed boolean not null default false, supplier_gate_passed boolean not null default false,
 route_gate_passed boolean not null default false, contribution_gate_passed boolean not null default false,
 compliance_gate_passed boolean not null default false, funding_gate_passed boolean not null default false,
 demand_score numeric(5,2) check (demand_score between 0 and 100),
 contribution_score numeric(5,2) check (contribution_score between 0 and 100),
 supplier_resilience_score numeric(5,2) check (supplier_resilience_score between 0 and 100),
 transport_score numeric(5,2) check (transport_score between 0 and 100),
 working_capital_score numeric(5,2) check (working_capital_score between 0 and 100),
 weighted_score numeric(5,2) generated always as (
  case when demand_gate_passed and supplier_gate_passed and route_gate_passed and contribution_gate_passed
   and compliance_gate_passed and funding_gate_passed and demand_score is not null and contribution_score is not null
   and supplier_resilience_score is not null and transport_score is not null and working_capital_score is not null
  then round(demand_score*0.30 + contribution_score*0.30 + supplier_resilience_score*0.15 + transport_score*0.15 + working_capital_score*0.10,2)
  else null end
 ) stored,
 rationale text not null, reviewed_by uuid not null references auth.users(id) on delete restrict,
 reviewed_at timestamptz not null default now(), created_at timestamptz not null default now(),
 constraint distribution_zone_review_company_zone_period unique(company_id,zone_id,review_period)
);
create index if not exists distribution_zone_reviews_company_zone_idx on public.distribution_zone_reviews(company_id,zone_id,reviewed_at desc);
alter table public.commercial_zones enable row level security;
alter table public.commercial_evidence_records enable row level security;
alter table public.distribution_zone_reviews enable row level security;
create policy commercial_zones_member_read on public.commercial_zones for select to authenticated using (
 exists(select 1 from public.company_memberships m where m.company_id=commercial_zones.company_id and m.user_id=(select auth.uid()) and m.active)
);
create policy commercial_zones_founder_manage on public.commercial_zones for all to authenticated using (
 exists(select 1 from public.company_memberships m where m.company_id=commercial_zones.company_id and m.user_id=(select auth.uid()) and m.active and m.role='founder_a')
) with check (
 exists(select 1 from public.company_memberships m where m.company_id=commercial_zones.company_id and m.user_id=(select auth.uid()) and m.active and m.role='founder_a')
);
create policy commercial_evidence_member_read on public.commercial_evidence_records for select to authenticated using (
 exists(select 1 from public.company_memberships m where m.company_id=commercial_evidence_records.company_id and m.user_id=(select auth.uid()) and m.active)
);
create policy commercial_evidence_staff_insert on public.commercial_evidence_records for insert to authenticated with check (
 created_by=(select auth.uid()) and exists(select 1 from public.company_memberships m where m.company_id=commercial_evidence_records.company_id and m.user_id=(select auth.uid()) and m.active and m.role in ('founder_a','founder_b','operations','sales'))
);
create policy commercial_evidence_staff_update on public.commercial_evidence_records for update to authenticated using (
 exists(select 1 from public.company_memberships m where m.company_id=commercial_evidence_records.company_id and m.user_id=(select auth.uid()) and m.active and m.role in ('founder_a','founder_b','operations','sales'))
) with check (
 exists(select 1 from public.company_memberships m where m.company_id=commercial_evidence_records.company_id and m.user_id=(select auth.uid()) and m.active and m.role in ('founder_a','founder_b','operations','sales'))
);
create policy commercial_evidence_founder_delete on public.commercial_evidence_records for delete to authenticated using (
 exists(select 1 from public.company_memberships m where m.company_id=commercial_evidence_records.company_id and m.user_id=(select auth.uid()) and m.active and m.role='founder_a')
);
create policy zone_reviews_member_read on public.distribution_zone_reviews for select to authenticated using (
 exists(select 1 from public.company_memberships m where m.company_id=distribution_zone_reviews.company_id and m.user_id=(select auth.uid()) and m.active)
);
create policy zone_reviews_founder_a_write on public.distribution_zone_reviews for all to authenticated using (
 reviewed_by=(select auth.uid()) and exists(select 1 from public.company_memberships m where m.company_id=distribution_zone_reviews.company_id and m.user_id=(select auth.uid()) and m.active and m.role='founder_a')
) with check (
 reviewed_by=(select auth.uid()) and exists(select 1 from public.company_memberships m where m.company_id=distribution_zone_reviews.company_id and m.user_id=(select auth.uid()) and m.active and m.role='founder_a')
);
grant select,insert,update,delete on public.commercial_evidence_records,public.commercial_zones,public.distribution_zone_reviews to authenticated;
grant select on public.products,public.companies,public.company_memberships to authenticated;
insert into public.company_memberships(company_id,user_id,role,active)
select c.id,u.id,'founder_a',true from public.companies c cross join auth.users u
where c.legal_name='PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C. (PROPOSED)'
and lower(u.email)=lower('yarednegatuassefa@gmail.com') on conflict do nothing;
insert into public.products(company_id,sku,name,category,unit,active)
select c.id,v.sku,v.name,'Household cleaning and hygiene','pack',true from public.companies c cross join (values
 ('PALMA-HYP-DET-01','Laundry detergent powder'),('PALMA-HYP-DISH-01','Dishwashing liquid')
) as v(sku,name) where c.legal_name='PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C. (PROPOSED)' on conflict do nothing;
insert into public.commercial_zones(company_id,code,name,notes)
select c.id,v.code,v.name,'Discovery candidate only. No verified retailer, supplier, route or demand is implied.'
from public.companies c cross join (values
 ('MERKATO','Merkato / Addis Ketema'),('SHOLA_MEG','Shola / Megenagna'),('LAFTO','Lafto / Haile Garment'),
 ('EHIL_BERENDA','Ehil Berenda / Mesalemiya'),('FIELD_OTHER','Other / field identified')
) as v(code,name) where c.legal_name='PALMA TECH SOLUTIONS, TRADING & VENTURES P.L.C. (PROPOSED)' on conflict(company_id,code) do nothing;
