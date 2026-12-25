
from pathlib import Path
from datetime import date, timedelta
import csv

out = Path("dw_bigdata_dataset_2026")
out.mkdir(exist_ok=True)


def write(name, fields, rows):
    with (out / name).open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        w.writerows(rows)


hubs = [
    {"hub_id": "H1", "hub_name": "Central", "district": "North"},
    {"hub_id": "H2", "hub_name": "Riverside", "district": "North"},
    {"hub_id": "H3", "hub_name": "Garden", "district": "South"},
    {"hub_id": "H4", "hub_name": "Hill", "district": "South"}
]

classes = [
    {"class_id": "R1", "class_name": "Brakes"},
    {"class_id": "R2", "class_name": "Drivetrain"},
    {"class_id": "R3", "class_name": "Wheels"}
]

events = []

for i in range(1, 121):

    hub = (
        "H1" if i % 5 < 3 else
        ("H2" if i % 5 == 3 else
         ("H3" if i % 2 else "H4"))
    )

    row = {
        "event_id": f"E{i:03d}v1",
        "job_id": f"J{i:03d}",
        "version": 1,
        "batch": 1,
        "service_date": str(
            date(2026, 10, 1) + timedelta(days=(i-1)//20)
        ),
        "hub_id": hub,
        "class_id": f"R{1+i%3}",
        "minutes": 20+i%31,
        "charge_npr": 400+(i%40)*25,
        "status": "Cancelled" if i % 11 == 0 else "Completed"
    }

    events.append(row)

    if i % 10 == 0:
        revised = dict(
            row,
            event_id=f"E{i:03d}v2",
            version=2,
            batch=2,
            minutes=row["minutes"]+6,
            charge_npr=row["charge_npr"]+200,
            status="Completed"
        )
        events.append(revised)

    if i % 20 == 0:
        events.append(
            dict(row, event_id=f"E{i:03d}v3", version=3, minutes=-5)
        )

    if i % 15 == 0:
        events.append(dict(row))


events.append({
    "event_id": "E999v1",
    "job_id": "J999",
    "version": 1,
    "batch": 1,
    "service_date": "2026-10-01",
    "hub_id": "H9",
    "class_id": "R1",
    "minutes": 30,
    "charge_npr": 500,
    "status": "Completed"
})

write("hubs.csv", list(hubs[0]), hubs)
write("repair_classes.csv", list(classes[0]), classes)
write("repair_events.csv", list(events[0]), list(reversed(events)))

print("Created", len(events), "repair-event rows in", out)
