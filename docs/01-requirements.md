# DocForge: Requirements (v1)

## 1. Purpose
DocForge is a multi-tenant service that turns XML data plus a versioned template into a PDF
and optionally emails it. Callers submit a job and receive a ticket immediately; processing is asynchronous.

## 2. Users
- **Tenant application**: a backend system of one company calling the API with an API key.
- **Operator** (us): watches metrics, handles failed jobs. No UI in v1.

## 3. Glossary
- **Tenant**: one customer organisation. Owns all its data.
- **Template**: a named document layout. Has immutable numbered versions.
- **Template version**: one saved text body of a template. Never edited, only added.
- **Job**: one request to produce a document from a template version plus XML.
- **Delivery**: one email to one recipient belonging to a job.

## 4. Functional requirements
| ID | Requirement | Acceptance (how we check it) |
|---|---|---|
| FR-1 | A tenant can create, list and fetch templates. Names are unique per tenant. | Duplicate name returns 409. |
| FR-2 | A template has immutable versions numbered 1, 2, 3... Each version holds a text body. The server picks the number. | Two concurrent creates never produce the same number. No update endpoint exists. |
| FR-3 | A tenant can submit a job: template, optional version, XML, channels. The API answers 202 with a job id. | Response in a normal case is only a database write. The job is stored with the resolved version. |
| FR-4 | A tenant can read a job's status and its event history. | Every status change appears as an event with time. |
| FR-5 | A tenant can download the PDF of a COMPLETED job. | Not completed gives 409. Expired gives 410. |
| FR-6 | Submitting with the same Idempotency-Key returns the original job and creates no second one. The same key with a different body is rejected. | Same key twice gives one job row. |
| FR-7 | Email delivery is tracked per recipient (PENDING, SENT, FAILED) with attempts and last error. | One failing recipient does not fail the others. |
| FR-8 | Every call needs an API key tied to exactly one tenant. Another tenant's ids always answer 404. | Cross-tenant read returns 404, never 403. |
| FR-9 | Jobs can be listed by status and date range, newest first, with cursor pagination. | Stable order while new jobs arrive. |

## 5. Non-functional requirements
| ID | Requirement |
|---|---|
| NFR-1 | `POST /v1/jobs` does not render anything inline. It records and queues. |
| NFR-2 | XML is hostile: max 1 MiB, no external entities or DTDs (XXE-safe parser). |
| NFR-3 | Processing is at-least-once. A crash never loses a job; repeated processing must not send a second email or corrupt state. |
| NFR-4 | Every status change is stored in `job_events` (audit trail). |
| NFR-5 | The schema changes only through Flyway migrations. Hibernate only validates. |
| NFR-6 | Errors use RFC 9457 Problem Details. |
| NFR-7 | Data is synthetic. No client data, names or formats from past employers. |
| NFR-8 | Jobs and their output are deleted after 30 days (`expires_at`). |
| NFR-9 | API keys are stored as SHA-256 hashes; the plain key is shown once at creation. |

## 6. Limits
| Item | Limit |
|---|---|
| XML size | 1 MiB |
| Template body | 256 KiB |
| Template name | 200 chars |
| Email recipients per job | 10 |
| Page size (lists) | default 20, max 100 |
| Retention | 30 days |

## 7. Out of scope for v1
Fax, print, UI, billing, template editor, user roles, S3/object storage, multi-region, webhooks.

## 8. Design decisions
- D-1: A job stores the resolved template version, never "latest".
- D-2: XML is inline JSON, stored on the job row.
- D-3: One PDF per job (columns on `jobs`); deliveries get a table.
- D-4: Retention 30 days via `expires_at`.
- D-5: Ids are prefixed random UUIDs (`tpl_`, `ver_`, `job_`, `dlv_`).
- D-6: Queue/outbox tables arrive in later migrations, not the baseline.
- D-7: Shared tables with `tenant_id`; the database enforces tenant consistency with composite foreign keys.

## 9. Known limitations (go in the README)
- Versions are numbered by the server; concurrency is handled by a unique constraint (409), locking comes later.
- No row-level security yet (next step).
