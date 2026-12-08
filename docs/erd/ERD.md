# CropCheck database ERD

Generated from the live schema at Alembic revision `c29e36425493` by `generate_erd.py`.
19 tables, 17 foreign keys. PostGIS adds `spatial_ref_sys`, which is left out.

Dashed lines are columns that hold another table's id without a foreign key.

Other formats in this folder: `erd.svg` (drawing), `cropcheck.dbml` (paste into
[dbdiagram.io](https://dbdiagram.io) to export PNG or PDF), `schema.sql` (schema-only dump), `index.html` (page).

```mermaid
erDiagram
    classes ||--o{ advice : "class_id"
    tenants ||--o{ api_keys : "tenant_id"
    tenants ||--o{ diagnosis_log : "tenant_id"
    farmers ||--o{ farmer_scans : "farmer_id"
    tenants ||--o{ farmer_scans : "tenant_id"
    workers |o--o{ farmer_scans : "worker_id"
    workers |o--o{ farmers : "created_by"
    tenants ||--o{ farmers : "tenant_id"
    places ||--o{ reports : "place_id"
    plans ||--o{ tenants : "plan_id"
    plans ||--o{ upgrade_requests : "plan_id"
    workers |o--o{ upgrade_requests : "requested_by"
    tenants ||--o{ upgrade_requests : "tenant_id"
    tenants ||--o{ usage_counters : "tenant_id"
    tenants ||--o{ usage_events : "tenant_id"
    workers ||--o{ worker_sessions : "worker_id"
    tenants ||--o{ workers : "tenant_id"
    classes |o..o{ farmer_scans : "primary_class (no FK)"
    classes |o..o{ contributions : "predicted_class (no FK)"
    advice {
        int id PK
        varchar class_id FK,UK
        varchar language UK
        json steps_now
        json prevention
        json do_not
        json safety
        varchar review_status "unreviewed | reviewed"
        varchar reviewer
        timestamptz reviewed_at
    }
    api_keys {
        int id PK
        int tenant_id FK
        varchar key_hash UK "SHA-256; the key itself is never stored"
        varchar prefix
        varchar status "active | revoked"
        timestamptz created_at
        timestamptz last_used_at
    }
    classes {
        varchar id PK
        varchar crop "cassava | maize"
        varchar kind "disease | pest | healthy"
        varchar name
        varchar technical_name
        varchar referral_type "dealer | clean_cuttings | extension_office"
    }
    contributions {
        int id PK
        varchar consent_version
        varchar crop "cassava | maize"
        varchar predicted_class "Holds a classes.id (no foreign key)"
        varchar file
        timestamptz created_at
    }
    diagnosis_log {
        bigint id PK
        int tenant_id FK
        varchar crop "cassava | maize"
        varchar verdict
        varchar model_version "Model version string"
        timestamptz created_at
    }
    farmer_scans {
        int id PK
        int tenant_id FK,UK
        int farmer_id FK
        int worker_id FK
        varchar client_id UK "Id from the phone; unique per tenant"
        varchar crop "cassava | maize"
        varchar verdict
        varchar primary_class "Holds a classes.id (no foreign key)"
        json findings
        varchar model_version "Model version string"
        timestamptz scanned_at
        timestamptz created_at
    }
    farmers {
        int id PK
        int tenant_id FK
        int created_by FK
        varchar name
        varchar phone
        varchar village
        varchar district
        text notes
        timestamptz created_at
        timestamptz updated_at
    }
    model_versions {
        int id PK
        varchar name UK
        varchar version UK
        varchar file
        varchar sha256
        json metrics
        varchar status "draft | live | retired"
    }
    otp_codes {
        int id PK
        varchar phone
        varchar code_hash
        int attempts
        timestamptz expires_at
        timestamptz consumed_at
        timestamptz created_at
    }
    packs {
        int id PK
        varchar kind UK "content | model"
        varchar name UK
        varchar version UK
        varchar file
        varchar sha256
        bigint size_bytes
        varchar min_app_version
        timestamptz published_at
    }
    places {
        int id PK
        varchar type "dealer | clean_cuttings | extension_office"
        varchar name
        varchar phone
        float8 latitude
        float8 longitude
        varchar district
        varchar landmark
        varchar hours
        text stocks
        bool certified
        date last_checked
        varchar source
        bool is_sample
        geography location "Generated from longitude/latitude, GiST index"
    }
    plans {
        int id PK
        varchar name UK
        int monthly_quota
        int rate_limit_per_minute
        json features "e.g. worker_tools, white_label"
        int price_ugx
    }
    reports {
        int id PK
        int place_id FK
        text message
        varchar status "open | resolved"
        timestamptz created_at
    }
    tenants {
        int id PK
        varchar name
        varchar slug UK
        int plan_id FK
        bool is_active
        varchar logo_url
        varchar primary_color
        varchar support_phone
        timestamptz created_at
    }
    upgrade_requests {
        int id PK
        int tenant_id FK
        int requested_by FK
        int plan_id FK
        varchar payment_reference
        varchar payer_phone
        varchar status "pending | approved | rejected"
        text staff_note
        timestamptz created_at
        timestamptz decided_at
    }
    usage_counters {
        int tenant_id PK,FK
        varchar bucket PK "month:YYYY-MM or minute:… window"
        int count
    }
    usage_events {
        bigint id PK
        int tenant_id FK
        varchar endpoint
        int status
        int latency_ms
        timestamptz created_at
    }
    worker_sessions {
        int id PK
        int worker_id FK
        varchar token_hash UK
        timestamptz expires_at
        timestamptz created_at
    }
    workers {
        int id PK
        int tenant_id FK
        varchar phone UK
        varchar name
        varchar role "worker | admin"
        bool is_active
        timestamptz created_at
    }
```
