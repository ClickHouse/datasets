# JPL Small-Body Database — every asteroid and comet JPL has an orbit for

Every asteroid and comet JPL has an orbit for: **1,573,014** of them, from Ceres down to the
provisional designations assigned last week. One row per body, holding the orbit fitted to its
observations and whatever anyone has managed to measure about the object itself.

- Source: <https://ssd-api.jpl.nasa.gov/doc/sbdb_query.html> (NASA/JPL Solar System Dynamics)
- Coverage: the whole catalog, as of the last weekly refresh
- Updates: weekly
- License: US Government work, not subject to copyright. Credit NASA/JPL-Caltech.

## Tables

| Table | Rows | Description |
|---|---|---|
| `jpl_sbdb_bodies` | 1.57 M | one small body: designation and name, orbit class, the six orbital elements at `epoch`, `moid` (how close its orbit comes to Earth's), and the measured `diameter`, `albedo`, `h` and `rot_per` where they exist |

## Reading it

```sql
-- the potentially hazardous asteroids, closest orbit to ours first
SELECT full_name, diameter, moid, class
FROM jpl_sbdb_bodies WHERE pha ORDER BY moid LIMIT 20;

-- the three interstellar visitors, by an eccentricity no planetary nudge explains
SELECT full_name, class, e, q, first_obs FROM jpl_sbdb_bodies WHERE e > 1.15 ORDER BY e DESC;
```

## What the columns mean

These are **osculating heliocentric elements** at the Julian date in `epoch` — a real Keplerian
orbit, unlike the mean elements in `celestrak_gp`. Two-body geometry will give you a rough position
from them, and will drift, because the planets perturb every one of these orbits. For a precise
position, feed the designation to JPL Horizons.

`a`, `q` and `moid` are in **astronomical units**; angles are degrees; `per` is days; `diameter` is
kilometres. `h` is absolute magnitude — smaller is brighter, and roughly, bigger.

`h`, `g`, `diameter`, `albedo` and `rot_per` are the table's only nullable columns, deliberately. A
diameter has been measured for perhaps one body in ten and an albedo for fewer; writing zero would
say "measured, and it is zero", which is the one thing none of them means. The monitor checks that
no diameter is ever zero.

## Drawing it

```bash
clickhouse client --database datasets --queries-file jpl_sbdb/queries/07_the_solar_system_on_one_day.sql > belt.png
clickhouse client --database datasets --queries-file jpl_sbdb/queries/08_kirkwood_gaps.sql               > kirkwood.png
```

![every asteroid on one day, from above the ecliptic](images/belt.png)

Where every body in the table is on 2026-06-09, the date JPL fits 94% of these orbits at, solved
from its six elements in SQL: Kepler's equation by twelve Newton steps in an `arrayFold`, then the
rotation out of the orbital plane. Nothing in it is drawn on purpose except the Sun and the three
grey circles (the orbits of Earth, Mars and Jupiter). The main belt is the blue ring. The **Trojans**
are the two green swarms sixty degrees ahead of and behind Jupiter, which is how you can tell where
Jupiter is without Jupiter being in the table. The **Hildas** are the yellow triangle around the
belt's outer edge, held in 3:2 resonance with Jupiter, so they bunch at its corners. The
**near-Earth objects** are red, and the bright knot among them sits where the Earth was that
day: an NEO is found when it passes close to us, so a sky survey's catalogue is densest around the
telescope.

![the Kirkwood gaps: semi-major axis against inclination](images/kirkwood.png)

Semi-major axis from 1.6 au (left) to 5.4 au (right), inclination from 0 to 35 degrees, as a log
density. The dark vertical slots are the **Kirkwood gaps**, where an orbital period would be a
simple fraction of Jupiter's. From the left they are 3:1 at 2.50 au, 5:2 at 2.82, 7:3 at 2.96, and
2:1 at 3.27, which closes the belt. Beyond the belt the same resonances work the other way and
*hold* bodies: the Hildas (3:2) are the faint column near 4 au, and the Trojans (1:1) are the one
at the right edge. The bright blobs inside the belt are collisional families, the debris of one
parent body still sharing its orbit. The Hungarias are the patch at upper left, too inclined to be
part of the belt proper.

## Notes

- `full_name` arrives space-padded in the source (`"     1 Ceres (A801 AA)"`) for fixed-width
  display. It is trimmed here.
- `spkid` is the only identifier that never changes. `pdes` changes when a provisional designation
  is numbered, and `name` is assigned years later if at all.
- `class` is the orbit class: `MBA` main belt (the great majority), `APO`/`ATE`/`AMO` the
  near-Earth groups, `TJN` Jupiter trojans, `CEN` centaurs, `TNO` trans-Neptunian, `HTC`/`JFC`
  comet families, `HYP`/`HYA` hyperbolic.
- There is no `prefix = 'I'` for the interstellar objects, which is the obvious guess and is wrong.
  1I/'Oumuamua is `HYA` and 2I/Borisov and 3I/ATLAS are `HYP`; what separates them from the ~490
  other hyperbolic bodies is the *degree* — e of 1.20, 3.36 and 6.14 against a crowd sitting at
  1.00-something after a planetary nudge.
- The monitor checks `q = a(1-e)` across the catalog. That identity is what catches a column read
  into the wrong field — the specific failure an API that returns bare arrays of strings invites.

## Being a good citizen

JPL's [fair use policy](https://ssd-api.jpl.nasa.gov/doc/) asks for one request at a time, an
application-specific User-Agent with contact details, and caching rather than re-requesting. The
whole catalog is eight serial requests of 200,000 bodies, so there is nothing to gain by being rude
about it; the loader sends a contact header and never runs two requests at once.

```bash
./jpl_sbdb/populate/run.sh
```
