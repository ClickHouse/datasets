#!/usr/bin/env python3
"""Polls GTFS-Realtime VehiclePositions feeds and prints TSV rows (timestamp, lat, lon, feed, vehicle_id, route_id, trip_id, bearing, speed)."""
import os, sys, time, urllib.request
from google.transit import gtfs_realtime_pb2

feeds = {}
for pair in os.environ.get("GTFS_FEEDS", "MBTA=https://cdn.mbta.com/realtime/VehiclePositions.pb").split(","):
    name, _, url = pair.partition("=")
    if url:
        feeds[name.strip()] = url.strip()

for name, url in feeds.items():
    try:
        data = urllib.request.urlopen(url, timeout=30).read()
        feed = gtfs_realtime_pb2.FeedMessage(); feed.ParseFromString(data)
    except Exception as e:
        print(f"[{name}] error: {e}", file=sys.stderr); continue
    for e in feed.entity:
        if not (e.HasField("vehicle") and e.vehicle.HasField("position")):
            continue
        v, p = e.vehicle, e.vehicle.position
        if not (-85.0511 < p.latitude < 85.0511 and -180 <= p.longitude <= 180):
            continue
        ts = v.timestamp or int(time.time())
        print("\t".join([time.strftime('%Y-%m-%d %H:%M:%S', time.gmtime(ts)), f"{p.latitude:.6f}", f"{p.longitude:.6f}", name,
                         v.vehicle.id or "", v.trip.route_id or "", v.trip.trip_id or "", f"{getattr(p, 'bearing', 0.0) or 0.0:.1f}", f"{getattr(p, 'speed', 0.0) or 0.0:.2f}"]))
