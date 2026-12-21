# DocForge: API contract (v1)

Base path: `/v1`. JSON in and out except the PDF download. Times are ISO-8601 UTC.
Auth: `Authorization: Bearer <api-key>` (the key decides the tenant; never send a tenant id).

## Templates
| Method | Path | Purpose | Success | Errors |
|---|---|---|---|---|
| POST | /v1/templates | Create template (optionally with first version) | 201 + Location | 400, 409 name exists |
| GET | /v1/templates | List (cursor pagination) | 200 | 400 |
| GET | /v1/templates/{id} | Fetch one with version summary | 200 | 404 |
| POST | /v1/templates/{id}/versions | Add a version (server picks number) | 201 + Location | 400, 404, 409 race |
| GET | /v1/templates/{id}/versions/{n} | Fetch one version incl. body | 200 | 404 |

No PUT, PATCH or DELETE on versions (they are immutable). `PUT` on any of these paths answers 405.

Create template request: `{ "name": "invoice", "body": "<optional first version text>" }`
Version response: `{ "id": "ver_...", "templateId": "tpl_...", "versionNo": 2, "createdAt": "..." }`

## Jobs
| Method | Path | Purpose | Success | Errors |
|---|---|---|---|---|
| POST | /v1/jobs | Submit a job | 202 + Location (new or replayed) | 400, 404 template, 409 key reuse, 413, 422 bad XML |
| GET | /v1/jobs/{id} | Status and details | 200 | 404 |
| GET | /v1/jobs | List, filters `status`, `from`, `to`, `limit`, `cursor` | 200 | 400 |
| GET | /v1/jobs/{id}/events | Status history | 200 | 404 |
| GET | /v1/jobs/{id}/output | Download PDF | 200 application/pdf | 404, 409 not completed, 410 expired |

Submit request (header `Idempotency-Key` optional but recommended):
```json
{
  "templateId": "tpl_...",
  "templateVersion": 2,
  "inputXml": "<invoice>...</invoice>",
  "channels": [
    { "type": "PDF" },
    { "type": "EMAIL", "to": ["a@example.com"], "subject": "Your document" }
  ]
}
```
`templateVersion` is optional (default: latest). The response always shows the resolved one:
```json
{ "id": "job_...", "status": "RECEIVED", "templateId": "tpl_...", "templateVersion": 2,
  "createdAt": "...", "expiresAt": "..." }
```

## Idempotency rules
- Same tenant + same `Idempotency-Key` + same body: return the original job (202, same id).
- Same key + different body: 409 (the key was already used for something else).
- No key: every call creates a new job.

## Pagination
Cursor (keyset) on `(createdAt desc, id)`. Response: `{ "items": [...], "nextCursor": "..." | null }`.
Cursors are opaque strings; callers must not parse them. Why not page numbers: they skip or repeat rows while new jobs arrive.

## Errors (RFC 9457 Problem Details)
`{ "type": "about:blank", "title": "...", "status": 400, "detail": "...", "errors": { "field": "message" } }`
| Status | When |
|---|---|
| 400 | Validation failed, bad header, bad cursor |
| 401 | Missing, unknown or revoked key |
| 404 | Not found OR belongs to another tenant (same answer, on purpose) |
| 405 | Method not allowed (e.g. PUT on versions) |
| 409 | Duplicate name, version race, idempotency key reused with different body, job not completed |
| 410 | Output expired |
| 413 | XML over 1 MiB |
| 422 | XML is not well-formed |
| 5xx | Our fault; never leaks internals |

## Operational
`GET /actuator/health` (no auth, no tenant data).
