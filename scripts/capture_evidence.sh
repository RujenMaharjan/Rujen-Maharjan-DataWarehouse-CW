#!/usr/bin/env bash
# Rebuilds the relational layer and saves every result WITH the command that produced it.
cd "$(dirname "$0")/.."
L=results/logs
mkdir -p "$L" && rm -f "$L"/*.txt
DB="docker compose exec -T -w /work postgres psql -U postgres -d rujen_civiccycle"

# show <logfile> <command...>  : logs "$ command", then its output
show() { local f=$1; shift; { echo "\$ $*"; "$@"; echo; } 2>&1 | tee -a "$L/$f"; }

# sql <logfile> "<statement>"  : logs the psql command, the SQL text, then the result
sql() { local f=$1 q=$2; { echo "\$ psql -U postgres -d rujen_civiccycle -c \"<query below>\""; echo "$q"; echo; $DB -c "$q"; echo; } 2>&1 | tee -a "$L/$f"; }

# sqlfile <logfile> <script.sql> : logs the command, echoes the script, results appear under each statement
sqlfile() { local f=$1 s=$2; { echo "\$ psql -U postgres -d rujen_civiccycle -a -f $s"; echo; $DB -a -f "$s"; echo; } 2>&1 | tee -a "$L/$f"; }

# ---- Environment versions
show 00_versions.txt docker compose exec -T postgres psql -U postgres -tAc "select version();"
show 00_versions.txt docker compose exec -T mongo mongosh --quiet --eval "db.version()"
show 00_versions.txt docker compose exec -T spark python -c "import pyspark; print(pyspark.__version__)"
show 00_versions.txt docker compose exec -T spark java -version
show 00_versions.txt docker compose ps

# ---- Run A: clean rebuild, one NiFi load
sqlfile 01_raw_load.txt sql/01_create_schema.sql
sqlfile 01_raw_load.txt sql/02_load_raw_data.sql
cp data/repair_events.csv nifi/landing/ ; sleep 15
sql 01_raw_load.txt "select (select count(*) from raw_repair_events) as raw_rows, (select count(*) from ref_hubs) as hubs, (select count(*) from ref_repair_classes) as classes, (select count(distinct event_id) from raw_repair_events) as distinct_events, (select count(distinct job_id) from raw_repair_events) as distinct_jobs;"

sqlfile 02_rules_and_warehouse_build.txt sql/03_deduplicate_validate.sql
sqlfile 02_rules_and_warehouse_build.txt sql/04_build_warehouse.sql
sql 02_rule_counts_runA.txt "select (select count(*) from stg_events_dedup) as deduped, (select count(*) from dup_deliveries) as dup_collapsed, (select count(*) from rejected_events) as rejected, (select count(*) from valid_events) as valid, (select count(*) from selected_events) as selected_jobs, (select count(*) from fact_completed_repair) as fact_jobs, (select sum(minutes) from fact_completed_repair) as total_minutes, (select sum(charge_npr) from fact_completed_repair) as total_charge;"

sql 03_rejects.txt "select event_id, job_id, reject_reason from rejected_events order by event_id;"
sql 04_tricky_jobs.txt "select job_id, event_id, version, status, minutes, charge_npr from selected_events where job_id in ('J011','J020','J110') order by job_id;"
sql 05_schema_keys.txt "\d fact_completed_repair"
sql 05_schema_keys.txt "\d dim_hub"
sql 05_schema_keys.txt "\d dim_repair_class"
sql 05_schema_keys.txt "\d dim_date"
sql 06_lineage.txt "select job_id, source_event_id, source_version, source_batch, source_src_row, run_id from fact_completed_repair where job_id in ('J001','J020','J110') order by job_id;"
sql 07_duplicate_job_refused.txt "insert into fact_completed_repair (job_id,date_key,hub_key,class_key,minutes,charge_npr,source_event_id,source_version,source_batch,source_src_row,run_id) select job_id,date_key,hub_key,class_key,minutes,charge_npr,source_event_id,source_version,source_batch,source_src_row,run_id from fact_completed_repair limit 1;"

sqlfile 08_rollup_denserank.txt sql/05_analytics_rollup_rank.sql
sqlfile 09_faulty_and_traces.txt sql/06_faulty_comparisons.sql
sqlfile 10_exports.txt sql/07_export_results.sql

# ---- Run B: replay the same input without clearing raw
cp data/repair_events.csv nifi/landing/ ; sleep 15
sqlfile 11_replay_runB.txt sql/03_deduplicate_validate.sql
sqlfile 11_replay_runB.txt sql/04_build_warehouse.sql
sql 11_replay_runB.txt "select (select count(*) from raw_repair_events) as raw_rows, (select count(*) from dup_deliveries) as dup_collapsed, count(*) as jobs, sum(minutes) as mins, sum(charge_npr) as charge from fact_completed_repair;"
echo "Done. Logs in $L"
