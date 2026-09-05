#!/usr/bin/env python3
# Streams the Kontur population hexagons from the GeoPackage (a SQLite database) as TSV: lat, lon, population, h3.
# Each geometry blob carries an envelope in EPSG:3857 meters; its centre is converted to lon/lat.
import sqlite3, struct, math, sys
R = 6378137.0
db = sqlite3.connect(sys.argv[1])
for geom, pop, h3 in db.execute('SELECT geom, population, h3 FROM population'):
    if geom is None or len(geom) < 40:
        continue
    flags = geom[3]
    if ((flags >> 1) & 0x07) != 1:
        continue
    le = '<' if (flags & 1) else '>'
    minx, maxx, miny, maxy = struct.unpack_from(le + '4d', geom, 8)
    x = (minx + maxx) / 2.0; y = (miny + maxy) / 2.0
    lon = x / R * 180.0 / math.pi
    lat = (2.0 * math.atan(math.exp(y / R)) - math.pi / 2.0) * 180.0 / math.pi
    if not (-85.0511 < lat < 85.0511 and -180 <= lon <= 180):
        continue
    sys.stdout.write(f"{lat:.6f}\t{lon:.6f}\t{pop:.2f}\t{h3}\n")
