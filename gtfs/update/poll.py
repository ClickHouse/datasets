#!/usr/bin/env python3
"""Polls GTFS-Realtime VehiclePositions feeds and prints new vehicle reports as TSV.

    poll.py <seen.tsv> <seconds> <interval>

Runs for <seconds>, fetching every feed once per <interval>, then exits, so that the caller's one
INSERT covers several minutes of polls and writes one part instead of one per poll.

A feed is a snapshot: a vehicle that has not reported since the last poll is in it again with the
same timestamp. Only a (feed, vehicle_id, timestamp) not seen before is printed. <seen.tsv> seeds
that memory with "feed<TAB>vehicle_id<TAB>unix timestamp" lines taken from the table itself, so a
restart does not write the current snapshot a second time.

That seed covers only the last two hours of the table (run.sh), so a report older than that would
be missing from it and be written again every cycle: feeds keep a parked vehicle's last report for
hours. Reports older than GTFS_MAX_AGE seconds (default 5400, inside the seed window) are skipped.

Columns, in order: timestamp, lat, lon, feed, vehicle_id, vehicle_label, route_id, trip_id,
direction_id, start_date, start_time, schedule_relationship, stop_id, current_stop_sequence,
current_status, occupancy_status, occupancy_percentage, bearing, speed. \\N is NULL.
"""
import os, sys, time, urllib.request
from google.transit import gtfs_realtime_pb2

R = gtfs_realtime_pb2
VP = R.VehiclePosition

feeds = {}
for pair in os.environ.get("GTFS_FEEDS", "MBTA=https://cdn.mbta.com/realtime/VehiclePositions.pb").split(","):
    name, _, url = pair.partition("=")
    if url.strip():
        feeds[name.strip()] = url.strip()

seen_path, seconds, interval = sys.argv[1], float(sys.argv[2]), float(sys.argv[3])
max_age = int(os.environ.get("GTFS_MAX_AGE", "5400"))
last = {}
with open(seen_path) as f:
    for line in f:
        parts = line.rstrip("\n").split("\t")
        if len(parts) == 3:
            last[(parts[0], parts[1])] = int(parts[2])


def clean(s):
    return s.replace("\\", "\\\\").replace("\t", "\\t").replace("\n", "\\n")


def opt(msg, field, fmt=str):
    return fmt(getattr(msg, field)) if msg.HasField(field) else "\\N"


def enum_name(enum, msg, field):
    return enum.Name(getattr(msg, field)) if msg.HasField(field) else ""


def date(s):
    return f"{s[0:4]}-{s[4:6]}-{s[6:8]}" if len(s) == 8 and s.isdigit() else "\\N"


def poll(name, url):
    req = urllib.request.Request(url, headers={"User-Agent": "clickhouse-datasets-gtfs/1.0"})
    data = urllib.request.urlopen(req, timeout=30).read()
    feed = R.FeedMessage()
    feed.ParseFromString(data)
    now = int(time.time())
    out = 0
    for e in feed.entity:
        if not (e.HasField("vehicle") and e.vehicle.HasField("position")):
            continue
        v, p, t = e.vehicle, e.vehicle.position, e.vehicle.trip
        if not (-85.0511 < p.latitude < 85.0511 and -180 <= p.longitude <= 180):
            continue
        vid = v.vehicle.id or e.id
        ts = v.timestamp or feed.header.timestamp or now
        if ts < now - max_age:
            continue
        key = (name, vid)
        if last.get(key, -1) >= ts:
            continue
        last[key] = ts
        sr = t.ScheduleRelationship.Name(t.schedule_relationship) if t.HasField("schedule_relationship") else ""
        print("\t".join([
            time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(ts)), f"{p.latitude:.7f}", f"{p.longitude:.7f}", clean(name),
            clean(vid), clean(v.vehicle.label), clean(t.route_id), clean(t.trip_id),
            opt(t, "direction_id"), date(t.start_date), clean(t.start_time), sr,
            clean(v.stop_id), opt(v, "current_stop_sequence"), enum_name(VP.VehicleStopStatus, v, "current_status"),
            enum_name(VP.OccupancyStatus, v, "occupancy_status"), opt(v, "occupancy_percentage"),
            opt(p, "bearing", lambda x: f"{x:.1f}"), opt(p, "speed", lambda x: f"{x:.2f}"),
        ]))
        out += 1
    sys.stdout.flush()
    return len(feed.entity), out


deadline = time.monotonic() + seconds
while True:
    started = time.monotonic()
    for name, url in feeds.items():
        try:
            poll(name, url)
        except Exception as e:
            print(f"[{name}] error: {e}", file=sys.stderr)
    if started + interval >= deadline:
        break
    time.sleep(max(0.0, started + interval - time.monotonic()))
