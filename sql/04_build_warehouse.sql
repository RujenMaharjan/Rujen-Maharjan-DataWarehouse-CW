-- PostgreSQL 16. Re-runnable: rebuilds the warehouse from selected_events.
DROP TABLE IF EXISTS fact_completed_repair, dim_date, dim_hub, dim_repair_class CASCADE;

CREATE TABLE dim_date (
    date_key   INTEGER PRIMARY KEY,          -- surrogate, YYYYMMDD
    full_date  DATE NOT NULL UNIQUE,
    year       INTEGER NOT NULL,
    month      INTEGER NOT NULL,
    day        INTEGER NOT NULL,
    day_name   TEXT NOT NULL
);

CREATE TABLE dim_hub (
    hub_key   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,   -- surrogate
    hub_id    TEXT NOT NULL UNIQUE,                               -- natural key
    hub_name  TEXT NOT NULL,
    district  TEXT NOT NULL
);

CREATE TABLE dim_repair_class (
    class_key   INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY, -- surrogate
    class_id    TEXT NOT NULL UNIQUE,                             -- natural key
    class_name  TEXT NOT NULL
);

-- Grain: one currently accepted completed repair job.
CREATE TABLE fact_completed_repair (
    repair_key       INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    job_id           TEXT NOT NULL UNIQUE,                        -- one fact per job
    date_key         INTEGER NOT NULL REFERENCES dim_date(date_key),
    hub_key          INTEGER NOT NULL REFERENCES dim_hub(hub_key),
    class_key        INTEGER NOT NULL REFERENCES dim_repair_class(class_key),
    minutes          INTEGER NOT NULL CHECK (minutes > 0),
    charge_npr       NUMERIC(12,2) NOT NULL CHECK (charge_npr >= 0),
    -- lineage to the selected source event
    source_event_id  TEXT NOT NULL,
    source_version   INTEGER NOT NULL,
    source_batch     INTEGER NOT NULL,
    source_src_row   INTEGER NOT NULL,
    run_id           TEXT NOT NULL
);

INSERT INTO dim_date (date_key, full_date, year, month, day, day_name)
SELECT to_char(d, 'YYYYMMDD')::int, d::date,
       extract(year from d)::int, extract(month from d)::int,
       extract(day from d)::int, trim(to_char(d, 'Day'))
FROM generate_series((SELECT min(service_date) FROM selected_events),
                     (SELECT max(service_date) FROM selected_events),
                     interval '1 day') AS g(d);

INSERT INTO dim_hub (hub_id, hub_name, district)
SELECT hub_id, hub_name, district FROM ref_hubs ORDER BY hub_id;

INSERT INTO dim_repair_class (class_id, class_name)
SELECT class_id, class_name FROM ref_repair_classes ORDER BY class_id;

-- Step 5 of the order: only now exclude jobs whose SELECTED status is Cancelled.
INSERT INTO fact_completed_repair
    (job_id, date_key, hub_key, class_key, minutes, charge_npr,
     source_event_id, source_version, source_batch, source_src_row, run_id)
SELECT s.job_id,
       to_char(s.service_date, 'YYYYMMDD')::int,
       h.hub_key, c.class_key,
       s.minutes, s.charge_npr,
       s.event_id, s.version, s.batch, s.src_row, s.run_id
FROM selected_events s
JOIN dim_hub h          ON h.hub_id = s.hub_id
JOIN dim_repair_class c ON c.class_id = s.class_id
WHERE s.status = 'Completed';
