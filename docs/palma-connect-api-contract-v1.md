# PALMA Connect API Contract v1

**Status:** First read-only API slice; implementation is subject to CI and review.  
**Audience:** PALMA application developers, integration developers and future governed agents.

## Design rules

- Human interfaces and agents consume the same domain capabilities.
- Authenticate first; resolve company membership server-side. A company identifier in a URL is a selector, never proof of authorization.
- Use the caller's cookie-bound Supabase session and existing RLS. Do not use a service-role key to bypass RLS.
- Keep endpoints versioned under `/api/v1`. Breaking contract changes require a new major version.
- Use narrow domain operations, not generic table, SQL or database-proxy endpoints.
- Read operations must be side-effect free and return `Cache-Control: private, no-store` for company data.
- Return stable machine-readable error codes. Do not expose SQL, provider, credential or internal exception details.
- Include operation identity, API version, generation time, tenant scope and explicit limitations.
- All data must be complete within a declared processing limit; never silently audit only the first page.
- Agent authentication, service principals, OAuth scopes, rate limiting and write-command idempotency are separate prerequisites. This first endpoint does not claim to implement them.

## First endpoint: supplier quotation evidence audit

`GET /api/v1/companies/{companyId}/procurement/quote-evidence-audit`

### Authentication and authorization

- Requires an authenticated PALMA Supabase session.
- Requires an active membership in the requested company, resolved by `resolvePalmaCompanyContext`.
- Company-scoped queries use the caller's RLS-bound Supabase session.
- Unauthenticated: HTTP 401, `UNAUTHENTICATED`.
- No active membership or no membership for the requested company: HTTP 403, `COMPANY_ACCESS_DENIED`.
- Identity/membership lookup unavailable: HTTP 503, `IDENTITY_UNAVAILABLE`.

### Data contract

Returns a deterministic audit of supplier quotations, supplier references and active product references already stored for the authorized company.

The audit flags missing or inconsistent evidence fields, expired/invalid quotation validity, unsupported currency, invalid costs, unverified quotations, prospect suppliers and missing supplier/product references. It does not verify supplier identity, rank suppliers, recommend purchases, calculate landed cost, approve a purchase, create an order or change records.

The as-of date is calculated in the `Africa/Addis_Ababa` timezone. All three datasets are read in pages of 500, with a maximum of 5,000 rows per dataset. If the configured limit is exceeded, the endpoint fails closed with HTTP 422, `DATASET_LIMIT_EXCEEDED`; it never returns a partial audit as complete.

### Success response

```json
{
  "ok": true,
  "data": {
    "companyId": "authorized-company-id",
    "audit": {
      "asOfDate": "YYYY-MM-DD",
      "quoteCount": 0,
      "cleanQuoteCount": 0,
      "affectedQuoteCount": 0,
      "issueCount": 0,
      "blockingCount": 0,
      "reviewCount": 0,
      "issues": [],
      "requiresHumanReview": true,
      "supplierVerificationPerformed": false,
      "purchaseRecommendationMade": false,
      "purchaseAuthorized": false
    },
    "scope": {
      "quoteRecords": 0,
      "supplierRecords": 0,
      "activeProductRecords": 0,
      "completeWithinConfiguredLimit": true,
      "supplierVerificationPerformed": false,
      "purchaseRecommendationMade": false,
      "purchaseAuthorized": false
    }
  },
  "meta": {
    "apiVersion": "v1",
    "operation": "procurement.quote_evidence_audit",
    "generatedAt": "ISO-8601",
    "asOfDate": "YYYY-MM-DD",
    "timezone": "Africa/Addis_Ababa",
    "readOnly": true,
    "humanReviewRequired": true
  }
}
```

### Error envelope

```json
{
  "ok": false,
  "error": {
    "code": "STABLE_MACHINE_READABLE_CODE",
    "message": "Safe explanation for the caller."
  }
}
```

| HTTP | Code | Meaning |
|---:|---|---|
| 400 | `INVALID_COMPANY_ID` | Invalid company selector |
| 401 | `UNAUTHENTICATED` | No authenticated user |
| 403 | `COMPANY_ACCESS_DENIED` | No active membership in selected company |
| 422 | `DATASET_LIMIT_EXCEEDED` | Dataset exceeds the complete-audit safety limit |
| 500 | `AUDIT_EXECUTION_FAILED` | Deterministic audit could not complete |
| 503 | `IDENTITY_UNAVAILABLE` | Membership/identity service unavailable |
| 503 | `DATA_SERVICE_UNAVAILABLE` | Supabase configuration unavailable |
| 503 | `DATA_READ_FAILED` | Complete company dataset could not be read |

## Future contract requirements

Before third-party agents can connect, PALMA Connect still needs a separately reviewed service-principal model, scoped credentials, token rotation/revocation, per-principal rate limits, request correlation, abuse monitoring and a published OpenAPI document. Before any write command, require strict schema validation, resource authorization, policy evaluation, idempotency, concurrency control, audit evidence and risk-appropriate human approval.

The first write tools must be draft-only or submission-only business commands. They must never expose generic SQL, arbitrary table writes, self-approval, journal posting, payments, tax filing or legal-rule activation.
