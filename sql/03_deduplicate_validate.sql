-- PostgreSQL 16. Re-runnable: rebuilds all derived tables from raw_repair_events.
DROP TABLE IF EXISTS selected_events, valid_events, rejected_events,
                     dup_deliveries, stg_events_dedup CASCADE;

-- Step 1: collapse exact duplicate deliveries by event_id (keep first delivery).
CREATE TABLE stg_events_dedup AS
SELECT DISTINCT ON (event_id) *
FROM raw_repair_events
ORDER BY event_id, src_row;

-- Audit trail of the deliveries that were collapsed.
CREATE TABLE dup_deliveries AS
SELECT r.src_row, r.event_id, r.job_id, d.src_row AS kept_src_row
FROM raw_repair_events r
JOIN stg_events_dedup d ON d.event_id = r.event_id
WHERE r.src_row <> d.src_row;

-- Step 2: validate. Invalid events are quarantined with a reason, never repaired.
CREATE TABLE rejected_events AS
SELECT e.*,
       concat_ws('; ',
         CASE WHEN h.hub_id   IS NULL THEN 'unknown hub_id' END,
         CASE WHEN c.class_id IS NULL THEN 'unknown class_id' END,
         CASE WHEN e.minutes IS NULL OR e.minutes <= 0 THEN 'non-positive minutes' END,
         CASE WHEN e.charge_npr IS NULL OR e.charge_npr < 0 THEN 'negative charge_npr' END
       ) AS reject_reason,
       now() AS rejected_at
FROM stg_events_dedup e
LEFT JOIN ref_hubs h           ON h.hub_id = e.hub_id
LEFT JOIN ref_repair_classes c ON c.class_id = e.class_id
WHERE h.hub_id IS NULL
   OR c.class_id IS NULL
   OR e.minutes IS NULL OR e.minutes <= 0
   OR e.charge_npr IS NULL OR e.charge_npr < 0;

CREATE TABLE valid_events AS
SELECT e.*
FROM stg_events_dedup e
WHERE NOT EXISTS (SELECT 1 FROM rejected_events r WHERE r.event_id = e.event_id);

-- Step 3: highest VALID version per job (by version, not file order or batch).
-- Cancelled events stay in the candidate set here.
CREATE TABLE selected_events AS
SELECT DISTINCT ON (job_id) *
FROM valid_events
ORDER BY job_id, version DESC;
