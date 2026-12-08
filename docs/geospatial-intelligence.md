# Palma Geospatial & Infrastructure Intelligence

## Purpose

Provide a disciplined geographic evidence layer for the proposed Addis Ababa domestic trading and distribution pilot. This is an intelligence aid, not a substitute for retailer interviews, supplier quotations, site visits, legal checks or transport quotations.

## First release: Addis Ababa distribution geography

Maintain separate records for:

1. **Retail demand points** — anonymous retailer code, approximate coordinates, interview evidence grade, product category, buying frequency and last verification date.
2. **Supplier and wholesale points** — supplier code, approximate location, product categories, quotation reference and quotation validity. Keep supplier contact details, bank details and confidential quotations in an access-controlled company system, not this repository.
3. **Infrastructure observations** — mapped object type, OSM element ID, coordinates/geometry, source URL, query timestamp, tags captured, evidence grade and field-verification status.
4. **Distribution zones** — operationally defined areas, route assumptions, travel-time evidence and service constraints. Do not infer travel time from straight-line distance.

## OpenInfraMap and OpenStreetMap

- OpenInfraMap is the preferred visual discovery interface for power, telecoms, petroleum and water infrastructure.
- OpenInfraMap's published architecture uses MapLibre GL JS, PostGIS, Imposm 3 and Tegola. We will consume its public map for discovery rather than run a global import stack.
- For small, targeted extracts, Overpass Turbo can produce GeoJSON or similar formats. Do not run large-area/high-frequency queries or treat public endpoints as an unlimited production API.
- OpenStreetMap data is licensed under ODbL. Preserve attribution and review database share-alike obligations before distributing derived databases or bulk extracts.
- The OpenInfraMap data is OSM data. It is not an authoritative utility registry.

## Evidence and decision controls

| Grade | Meaning | Permitted use |
|---|---|---|
| A | Independently field-verified or supported by a current authoritative document | Operational planning, subject to document scope |
| B | Specific, attributable verbal confirmation or recent supplier/retailer statement | Provisional planning; seek corroboration |
| C | OpenStreetMap/OpenInfraMap mapped feature or unverified online reference | Discovery and fieldwork prioritisation only |
| D | Assumption, inferred location or unverified route estimate | Hypothesis only |

An OSM feature alone is Grade C, not Grade A. A mapped substation does not prove available connection capacity; a mapped power line does not prove reliable electricity; a mapped road does not establish vehicle access or current road condition.

## First-pass field validation

For each promising retail/supplier cluster:

1. Identify mapped transport and utility context.
2. Verify the physical location and access with a field visit or trusted local source.
3. Obtain route/time and delivery-cost quotations from actual carriers or suppliers.
4. Confirm retailer demand using the existing anonymous retailer interview process.
5. Calculate delivered cost, gross contribution, cash conversion and working-capital exposure.
6. Present findings to Founder A. Geospatial evidence does not authorise a purchase.

## Privacy and security

- Use approximate coordinates for retailer and supplier points in shared reports.
- Do not commit personal contacts, home addresses, bank details, national IDs or sensitive supplier documents.
- Do not store customer-level routes or individual movement histories.
- Restrict exact commercial site locations to the authorised operating workspace where needed.

## Current limitations

- No Palma retailer, supplier or warehouse locations have yet been verified in this module.
- No inventory purchase is authorised by this module.
- No route optimisation, live traffic, electricity reliability, telecom coverage or utility capacity is provided.
- OSM completeness and recency vary by locality. Record query date and verify important features in the field.

## Data model for future application

See `../templates/geospatial-observations.csv`. Keep source observations immutable; add a new verification event rather than silently overwriting the original OSM observation.
