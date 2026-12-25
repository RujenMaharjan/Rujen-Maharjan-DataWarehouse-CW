\copy ref_hubs FROM 'data/hubs.csv' CSV HEADER
\copy ref_repair_classes FROM 'data/repair_classes.csv' CSV HEADER
\copy raw_repair_events (event_id, job_id, version, batch, service_date, hub_id, class_id, minutes, charge_npr, status) FROM 'data/repair_events.csv' CSV HEADER
