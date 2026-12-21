# DocForge: Database schema (v1 baseline)

Ids are app-generated strings: `tpl_`, `ver_`, `job_`, `dlv_` + 32 hex chars, and `ten_`, `key_` for tenants and keys.
Times are `timestamptz`. `job_events.id` is a database identity (order matters, nobody guesses it).

```mermaid
erDiagram
    tenants ||--o{ api_keys : has
    tenants ||--o{ templates : owns
    templates ||--|{ template_versions : has
    template_versions ||--o{ jobs : "used by"
    tenants ||--o{ jobs : submits
    jobs ||--|{ job_events : records
    jobs ||--o{ deliveries : "emails via"
```

## Tables
| Table | Key columns | Constraints that enforce rules |
|---|---|---|
| tenants | id, name, created_at | PK |
| api_keys | id, tenant_id, key_hash, key_prefix, created_at, revoked_at | UNIQUE(key_hash); FK tenant |
| templates | id, tenant_id, name, created_at | UNIQUE(tenant_id,name) [inv 8]; UNIQUE(id,tenant_id) |
| template_versions | id, template_id, tenant_id, version_no, body, created_at | UNIQUE(template_id,version_no) [inv 2]; composite FK (template_id,tenant_id) [inv 3]; body max 256 KiB |
| jobs | id, tenant_id, template_version_id, status, input_xml, channels, idempotency_key, request_hash, attempts, last_error, output_*, timestamps, expires_at | composite FK to version [inv 3, 4]; CHECK status list; CHECK output iff COMPLETED [inv 5]; UNIQUE(tenant_id,idempotency_key) [inv 7]; xml max 1 MiB |
| job_events | id, job_id, tenant_id, from_status, to_status, message, created_at | composite FK to job, ON DELETE CASCADE; insert-only by convention [inv 6] |
| deliveries | id, job_id, tenant_id, recipient, status, attempts, last_error, sent_at, timestamps | UNIQUE(job_id,recipient); composite FK to job, ON DELETE CASCADE |

## Indexes and the query each one serves
| Index | Query |
|---|---|
| jobs (tenant_id, created_at DESC, id DESC) | `GET /v1/jobs` newest first, keyset pagination |
| jobs (tenant_id, status, created_at DESC, id DESC) | `GET /v1/jobs?status=...` |
| jobs (expires_at) | nightly retention cleanup |
| jobs (template_version_id) | joins from a version to its jobs |
| job_events (job_id, id) | `GET /v1/jobs/{id}/events` in order |
| deliveries (job_id) | deliveries of one job |
| UNIQUE constraints | also act as indexes (name lookup, key-hash lookup, idempotency lookup, latest version) |

## Not in the baseline (arrive later by new migration)
Outbox table, worker locks and heartbeats, row-level security, trigger that blocks UPDATE on job_events.
