-- Q1(c)(i): district, hub and grand totals using ROLLUP + GROUPING indicators
SELECT CASE WHEN GROUPING(h.district) = 1 THEN 'GRAND TOTAL'
            WHEN GROUPING(h.hub_name) = 1 THEN 'District subtotal'
            ELSE 'Hub' END                AS level,
       CASE WHEN GROUPING(h.district) = 1 THEN 'ALL' ELSE h.district END AS district,
       CASE WHEN GROUPING(h.hub_name) = 1 THEN 'ALL' ELSE h.hub_name END AS hub,
       COUNT(*)           AS jobs,
       SUM(f.minutes)     AS total_minutes,
       SUM(f.charge_npr)  AS total_charge_npr
FROM fact_completed_repair f
JOIN dim_hub h ON h.hub_key = f.hub_key
GROUP BY ROLLUP (h.district, h.hub_name)
ORDER BY GROUPING(h.district), h.district, GROUPING(h.hub_name), h.hub_name;

-- Q1(c)(ii): rank repair classes by total charge within each district
WITH class_totals AS (
    SELECT h.district, c.class_name,
           COUNT(*)          AS jobs,
           SUM(f.minutes)    AS total_minutes,
           SUM(f.charge_npr) AS total_charge_npr
    FROM fact_completed_repair f
    JOIN dim_hub h          ON h.hub_key = f.hub_key
    JOIN dim_repair_class c ON c.class_key = f.class_key
    GROUP BY h.district, c.class_name
)
SELECT district, class_name, jobs, total_minutes, total_charge_npr,
       DENSE_RANK() OVER (PARTITION BY district ORDER BY total_charge_npr DESC) AS charge_rank
FROM class_totals
ORDER BY district, charge_rank, class_name;

-- TEST CASE (separate from core data, touches no warehouse table):
-- shows that DENSE_RANK keeps ties and does not skip the next rank, unlike RANK.
SELECT district, class_name, total_charge,
       DENSE_RANK() OVER (PARTITION BY district ORDER BY total_charge DESC) AS dense_rank,
       RANK()       OVER (PARTITION BY district ORDER BY total_charge DESC) AS plain_rank
FROM (VALUES ('Test','A',1000), ('Test','B',1000), ('Test','C',700))
     AS t(district, class_name, total_charge)
ORDER BY dense_rank, class_name;
