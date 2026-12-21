# DocForge: Domain model (v1)

## Entities
| Entity | One-line meaning | Owns / belongs to |
|---|---|---|
| Tenant | A customer organisation | Owns everything below |
| ApiKey | A secret that identifies one tenant | Belongs to a tenant; can be revoked |
| Template | Named layout | Belongs to a tenant; has many versions |
| TemplateVersion | One immutable saved body | Belongs to a template (and tenant) |
| Job | One request to produce a document | Belongs to a tenant; points to ONE template version |
| JobEvent | One status change of a job (audit) | Belongs to a job; append-only |
| Delivery | One email to one recipient | Belongs to a job |

## Relationships
```mermaid
erDiagram
    TENANT ||--o{ API_KEY : has
    TENANT ||--o{ TEMPLATE : owns
    TEMPLATE ||--|{ TEMPLATE_VERSION : has
    TENANT ||--o{ JOB : submits
    TEMPLATE_VERSION ||--o{ JOB : "rendered with"
    JOB ||--|{ JOB_EVENT : records
    JOB ||--o{ DELIVERY : "emails via"
```

## Job life cycle
```mermaid
stateDiagram-v2
    [*] --> RECEIVED
    RECEIVED --> QUEUED
    QUEUED --> PROCESSING
    PROCESSING --> COMPLETED
    PROCESSING --> FAILED
    FAILED --> QUEUED: retry
    FAILED --> DEAD: retries used up
    COMPLETED --> [*]
    DEAD --> [*]
```
Only these moves are allowed. Anything else is a bug and must be refused by the code.

## Rules that must always be true (invariants)
1. A template version is never changed after creation.
2. Version numbers of one template are 1, 2, 3... with no duplicates.
3. A job, its template version and the version's template all belong to the same tenant (the database enforces this).
4. A job always stores the version it used.
5. A COMPLETED job has an output; a job that is not COMPLETED has none.
6. `job_events` rows are only inserted, never updated or deleted (until retention cleanup).
7. Same tenant plus same idempotency key means the same job.
8. A tenant's template names are unique within that tenant (two tenants may both have "invoice").

## What is NOT an entity (and why)
- **Channel**: a value inside the job request (`PDF`, `EMAIL`), not its own table. Only email recipients need rows, as Delivery.
- **Output file**: columns on Job, because v1 has exactly one PDF per job.
