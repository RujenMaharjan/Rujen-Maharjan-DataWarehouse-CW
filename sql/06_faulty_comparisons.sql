DROP VIEW IF EXISTS faulty1_all_completed_events, faulty2_v1_only CASCADE;

-- Faulty 1: sum every valid Completed event (all versions)
CREATE VIEW faulty1_all_completed_events AS
SELECT * FROM valid_events WHERE status = 'Completed';

-- Faulty 2: version 1 only, then filter cancellations
CREATE VIEW faulty2_v1_only AS
SELECT * FROM valid_events WHERE version = 1 AND status = 'Completed';

-- Q1(d) evidence table
WITH c  AS (SELECT count(*) jobs, sum(minutes) mins, sum(charge_npr) chg FROM fact_completed_repair),
     f1 AS (SELECT count(*) jobs, sum(minutes) mins, sum(charge_npr) chg FROM faulty1_all_completed_events),
     f2 AS (SELECT count(*) jobs, sum(minutes) mins, sum(charge_npr) chg FROM faulty2_v1_only)
SELECT 'Correct load' AS approach, c.jobs, c.mins AS total_minutes, c.chg AS total_charge_npr,
       0 AS job_count_error, 0 AS charge_error
FROM c
UNION ALL
SELECT 'Faulty 1: every valid Completed event', f1.jobs, f1.mins, f1.chg,
       f1.jobs - c.jobs, f1.chg - c.chg FROM f1, c
UNION ALL
SELECT 'Faulty 2: version 1 only, then drop cancelled', f2.jobs, f2.mins, f2.chg,
       f2.jobs - c.jobs, f2.chg - c.chg FROM f2, c;

-- Trace A: repeated versions (Faulty 1 counts one job more than once)
SELECT f.job_id,
       string_agg(f.event_id, ', ' ORDER BY f.version) AS events_counted_by_faulty1,
       count(*)           AS rows_counted,
       sum(f.charge_npr)  AS faulty1_charge,
       fr.charge_npr      AS correct_charge,
       fr.source_event_id AS correct_event
FROM faulty1_all_completed_events f
JOIN fact_completed_repair fr ON fr.job_id = f.job_id
GROUP BY f.job_id, fr.charge_npr, fr.source_event_id
HAVING count(*) > 1
ORDER BY f.job_id;

-- Trace B: status change across versions (v1 Cancelled, later version Completed)
SELECT job_id, event_id, version, status, minutes, charge_npr
FROM valid_events WHERE job_id IN ('J110', 'J011')
ORDER BY job_id, version;

-- Jobs that Faulty 2 loses although they are correctly Completed
SELECT fr.job_id, fr.source_event_id AS correct_event, fr.source_version
FROM fact_completed_repair fr
LEFT JOIN faulty2_v1_only f ON f.job_id = fr.job_id
WHERE f.job_id IS NULL;

-- Trace C: invalid latest revision rejected, previous valid revision stays current
SELECT r.job_id, r.event_id AS rejected_event, r.version AS rejected_version,
       r.minutes AS rejected_minutes, r.reject_reason,
       fr.source_event_id AS kept_event, fr.source_version AS kept_version
FROM rejected_events r
JOIN fact_completed_repair fr ON fr.job_id = r.job_id
ORDER BY r.job_id;

-- Trace D: revised values ignored by Faulty 2
SELECT f.job_id, f.event_id AS v1_event, f.charge_npr AS faulty2_charge,
       fr.source_event_id AS correct_event, fr.charge_npr AS correct_charge,
       fr.charge_npr - f.charge_npr AS charge_missed
FROM faulty2_v1_only f
JOIN fact_completed_repair fr ON fr.job_id = f.job_id
WHERE fr.charge_npr <> f.charge_npr
ORDER BY f.job_id;
