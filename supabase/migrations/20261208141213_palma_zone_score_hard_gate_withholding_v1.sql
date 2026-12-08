-- Applied to Palma-ERP-Production as 20261208141213.
alter table public.distribution_zone_reviews drop column weighted_score;
alter table public.distribution_zone_reviews add column weighted_score numeric(5,2) generated always as (
 case when demand_gate_passed and supplier_gate_passed and route_gate_passed and contribution_gate_passed
  and compliance_gate_passed and funding_gate_passed and demand_score is not null and contribution_score is not null
  and supplier_resilience_score is not null and transport_score is not null and working_capital_score is not null
 then round(demand_score*0.30 + contribution_score*0.30 + supplier_resilience_score*0.15 + transport_score*0.15 + working_capital_score*0.10,2)
 else null end
) stored;
