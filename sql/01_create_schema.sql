-- PostgreSQL 16. Re-runnable: rebuilds the raw layer from scratch.
DROP TABLE IF EXISTS raw_repair_events CASCADE;
DROP TABLE IF EXISTS ref_hubs CASCADE;
DROP TABLE IF EXISTS ref_repair_classes CASCADE;

CREATE TABLE ref_hubs (
    hub_id    TEXT PRIMARY KEY,
    hub_name  TEXT NOT NULL,
    district  TEXT NOT NULL
);

CREATE TABLE ref_repair_classes (
    class_id   TEXT PRIMARY KEY,
    class_name TEXT NOT NULL
);

-- Raw events exactly as delivered, plus lineage columns.
-- No unique constraint on event_id: duplicate deliveries must be kept here.
CREATE TABLE raw_repair_events (
    src_row      INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    event_id     TEXT,
    job_id       TEXT,
    version      INTEGER,
    batch        INTEGER,
    service_date DATE,
    hub_id       TEXT,
    class_id     TEXT,
    minutes      INTEGER,
    charge_npr   NUMERIC(12,2),
    status       TEXT,
    run_id       TEXT DEFAULT 'run_001',
    loaded_at    TIMESTAMPTZ DEFAULT now()
);
