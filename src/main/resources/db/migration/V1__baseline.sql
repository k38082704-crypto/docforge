-- DocForge v1 baseline schema. See docs/04-schema.md

CREATE TABLE tenants (
    id          varchar(40)  PRIMARY KEY,
    name        varchar(200) NOT NULL,
    created_at  timestamptz  NOT NULL DEFAULT now()
);

CREATE TABLE api_keys (
    id          varchar(40)  PRIMARY KEY,
    tenant_id   varchar(40)  NOT NULL REFERENCES tenants(id),
    key_hash    char(64)     NOT NULL,
    key_prefix  varchar(12)  NOT NULL,
    created_at  timestamptz  NOT NULL DEFAULT now(),
    revoked_at  timestamptz,
    CONSTRAINT uq_api_keys_hash UNIQUE (key_hash)
);
CREATE INDEX idx_api_keys_tenant ON api_keys (tenant_id);

CREATE TABLE templates (
    id          varchar(40)  PRIMARY KEY,
    tenant_id   varchar(40)  NOT NULL REFERENCES tenants(id),
    name        varchar(200) NOT NULL,
    created_at  timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT uq_templates_tenant_name UNIQUE (tenant_id, name),
    CONSTRAINT uq_templates_id_tenant   UNIQUE (id, tenant_id)
);

CREATE TABLE template_versions (
    id          varchar(40)  PRIMARY KEY,
    template_id varchar(40)  NOT NULL,
    tenant_id   varchar(40)  NOT NULL,
    version_no  int          NOT NULL,
    body        text         NOT NULL,
    created_at  timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT ck_versions_no   CHECK (version_no >= 1),
    CONSTRAINT ck_versions_body CHECK (char_length(body) <= 262144),
    CONSTRAINT uq_versions_template_no  UNIQUE (template_id, version_no),
    CONSTRAINT uq_versions_id_tenant    UNIQUE (id, tenant_id),
    CONSTRAINT fk_versions_template FOREIGN KEY (template_id, tenant_id)
        REFERENCES templates (id, tenant_id)
);

CREATE TABLE jobs (
    id                  varchar(40)  PRIMARY KEY,
    tenant_id           varchar(40)  NOT NULL REFERENCES tenants(id),
    template_version_id  varchar(40) NOT NULL,
    status              varchar(20)  NOT NULL DEFAULT 'RECEIVED',
    input_xml           text         NOT NULL,
    channels            jsonb        NOT NULL,
    idempotency_key     varchar(255),
    request_hash        char(64),
    attempts            int          NOT NULL DEFAULT 0,
    last_error          text,
    output_path         varchar(500),
    output_size_bytes   bigint,
    output_sha256       char(64),
    created_at          timestamptz  NOT NULL DEFAULT now(),
    updated_at          timestamptz  NOT NULL DEFAULT now(),
    completed_at        timestamptz,
    expires_at          timestamptz  NOT NULL,
    CONSTRAINT ck_jobs_status CHECK (status IN
        ('RECEIVED','QUEUED','PROCESSING','COMPLETED','FAILED','DEAD')),
    CONSTRAINT ck_jobs_xml_size CHECK (char_length(input_xml) <= 1048576),
    CONSTRAINT ck_jobs_output CHECK ((status = 'COMPLETED') = (output_path IS NOT NULL)),
    CONSTRAINT ck_jobs_idempotency CHECK ((idempotency_key IS NULL) = (request_hash IS NULL)),
    CONSTRAINT uq_jobs_tenant_idem UNIQUE (tenant_id, idempotency_key),
    CONSTRAINT uq_jobs_id_tenant   UNIQUE (id, tenant_id),
    CONSTRAINT fk_jobs_version FOREIGN KEY (template_version_id, tenant_id)
        REFERENCES template_versions (id, tenant_id)
);
CREATE INDEX idx_jobs_tenant_created        ON jobs (tenant_id, created_at DESC, id DESC);
CREATE INDEX idx_jobs_tenant_status_created ON jobs (tenant_id, status, created_at DESC, id DESC);
CREATE INDEX idx_jobs_expires               ON jobs (expires_at);
CREATE INDEX idx_jobs_version               ON jobs (template_version_id);

CREATE TABLE job_events (
    id          bigint       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    job_id      varchar(40)  NOT NULL,
    tenant_id   varchar(40)  NOT NULL,
    from_status varchar(20),
    to_status   varchar(20)  NOT NULL,
    message     text,
    created_at  timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT fk_events_job FOREIGN KEY (job_id, tenant_id)
        REFERENCES jobs (id, tenant_id) ON DELETE CASCADE
);
CREATE INDEX idx_events_job ON job_events (job_id, id);

CREATE TABLE deliveries (
    id          varchar(40)  PRIMARY KEY,
    job_id      varchar(40)  NOT NULL,
    tenant_id   varchar(40)  NOT NULL,
    recipient   varchar(320) NOT NULL,
    status      varchar(10)  NOT NULL DEFAULT 'PENDING',
    attempts    int          NOT NULL DEFAULT 0,
    last_error  text,
    sent_at     timestamptz,
    created_at  timestamptz  NOT NULL DEFAULT now(),
    updated_at  timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT ck_deliveries_status CHECK (status IN ('PENDING','SENT','FAILED')),
    CONSTRAINT uq_deliveries_job_recipient UNIQUE (job_id, recipient),
    CONSTRAINT fk_deliveries_job FOREIGN KEY (job_id, tenant_id)
        REFERENCES jobs (id, tenant_id) ON DELETE CASCADE
);
CREATE INDEX idx_deliveries_job ON deliveries (job_id);
