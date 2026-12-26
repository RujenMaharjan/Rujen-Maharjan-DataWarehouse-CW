CREATE OR REPLACE VIEW v_q1c_rollup AS
SELECT CASE WHEN GROUPING(h.district) = 1 THEN 'GRAND TOTAL'
            WHEN GROUPING(h.hub_name) = 1 THEN 'District subtotal'
            ELSE 'Hub' END AS level,
       CASE WHEN GROUPING(h.district) = 1 THEN 'ALL' ELSE h.district END AS district,
       CASE WHEN GROUPING(h.hub_name) = 1 THEN 'ALL' ELSE h.hub_name END AS hub,
       COUNT(*) AS jobs, SUM(f.minutes) AS total_minutes, SUM(f.charge_npr) AS total_charge_npr
FROM fact_completed_repair f JOIN dim_hub h ON h.hub_key = f.hub_key
GROUP BY ROLLUP (h.district, h.hub_name)
ORDER BY GROUPING(h.district), h.district, GROUPING(h.hub_name), h.hub_name;

CREATE OR REPLACE VIEW v_q1c_dense_rank AS
WITH t AS (
  SELECT h.district, c.class_name, COUNT(*) AS jobs,
         SUM(f.minutes) AS total_minutes, SUM(f.charge_npr) AS total_charge_npr
  FROM fact_completed_repair f
  JOIN dim_hub h ON h.hub_key = f.hub_key
  JOIN dim_repair_class c ON c.class_key = f.class_key
  GROUP BY h.district, c.class_name)
SELECT district, class_name, jobs, total_minutes, total_charge_npr,
       DENSE_RANK() OVER (PARTITION BY district ORDER BY total_charge_npr DESC) AS charge_rank
FROM t ORDER BY district, charge_rank, class_name;

CREATE OR REPLACE VIEW v_q1d_evidence AS
WITH c  AS (SELECT count(*) jobs, sum(minutes) mins, sum(charge_npr) chg FROM fact_completed_repair),
     f1 AS (SELECT count(*) jobs, sum(minutes) mins, sum(charge_npr) chg FROM faulty1_all_completed_events),
     f2 AS (SELECT count(*) jobs, sum(minutes) mins, sum(charge_npr) chg FROM faulty2_v1_only)
SELECT 'Correct load' AS approach, c.jobs, c.mins AS total_minutes, c.chg AS total_charge_npr,
       0 AS job_count_error, 0 AS charge_error FROM c
UNION ALL SELECT 'Faulty 1: every valid Completed event', f1.jobs, f1.mins, f1.chg, f1.jobs - c.jobs, f1.chg - c.chg FROM f1, c
UNION ALL SELECT 'Faulty 2: version 1 only, then drop cancelled', f2.jobs, f2.mins, f2.chg, f2.jobs - c.jobs, f2.chg - c.chg FROM f2, c;

\copy (SELECT * FROM v_q1c_rollup) TO 'results/sql/q1c_rollup.csv' CSV HEADER
\copy (SELECT * FROM v_q1c_dense_rank) TO 'results/sql/q1c_dense_rank.csv' CSV HEADER
\copy (SELECT * FROM v_q1d_evidence) TO 'results/sql/q1d_evidence.csv' CSV HEADER
\copy fact_completed_repair TO 'results/sql/fact_completed_repair.csv' CSV HEADER
\copy rejected_events TO 'results/sql/rejected_events.csv' CSV HEADER
\copy dup_deliveries TO 'results/sql/dup_deliveries.csv' CSV HEADER
