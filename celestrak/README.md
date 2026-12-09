# CelesTrak orbital elements — where everything in Earth orbit is, and where it has been

Where everything in Earth orbit is, and where it has been. Two tables: a catalog of every object the
US Space Force has tracked since 1957, and an accumulating archive of the orbital elements CelesTrak
publishes for the ones still up there.

CelesTrak serves only the *current* elements — ask it tomorrow and yesterday's are gone. This dataset
keeps every set it has ever served, which is the part that cannot be got any other way: orbits
decaying, stations reboosting, a constellation raising itself into its shell one plane at a time.

- Source: <https://celestrak.org> — Dr T.S. Kelso's republication of the USSF public catalog
- Coverage: the catalog runs from 1957-10-04 (Sputnik's rocket body); elements accumulate from the
  day this dataset was first loaded
- Updates: every six hours, well inside CelesTrak's limits — see *Being a good citizen* below
- License: the underlying element sets and catalog are US Government work and not copyrightable.
  CelesTrak's compilation and service are free to use under their
  [usage policy](https://celestrak.org/usage-policy.php); please credit CelesTrak.

## Tables

| Table | Rows | Description |
|---|---|---|
| `celestrak_gp` | grows ~17 k/day | one element set for one object at one epoch: `mean_motion`, `eccentricity`, `inclination`, `bstar` and the rest of the SGP4 mean elements. Active satellites only (CelesTrak's `active` group); debris and spent stages are in `celestrak_satcat` alone |
| `celestrak_satcat` | 70,813 | one object: `object_type`, `owner`, `launch_date`, `launch_site`, `decay_date`, `apogee`/`perigee`, radar cross-section |

## These are not positions

`celestrak_gp` holds **mean elements in the TEME frame**, and they are meaningless without SGP4.
They are not osculating elements: you cannot turn them into a position with Keplerian geometry and
get the right answer, because the model they were fitted to has the drag and the oblateness of the
Earth baked into it. Propagate them with SGP4, and only near their epoch — a week either side is
already poor.

If you want a real Keplerian orbit, `jpl_sbdb_bodies` has those for small bodies; if you want a
position, `jpl_horizons_vectors` has those for spacecraft.

## The five-digit catalog ran out

On **2026-07-11** the catalog passed 99,999. New objects are numbered from 100,000 up, and a classic
Two-Line Element set has nowhere to put a sixth digit — the field is five characters wide and has
been since the 1960s. CelesTrak's answer is to serve the same data as JSON (the CCSDS OMM form),
which has no such limit and no two-digit year either.

This loader reads the JSON and always did. If you have code that parses TLE text, it is already
incomplete and will get more so.

## Drawing it

```bash
clickhouse client --database datasets --queries-file celestrak/queries/07_the_shells.sql              > shells.png
clickhouse client --database datasets --queries-file celestrak/queries/08_from_above_the_pole.sql     > orbits.png
clickhouse client --database datasets --queries-file celestrak/queries/09_climbing_into_the_shells.sql > climbing.png
```

![low Earth orbit: mean altitude against inclination](images/shells.png)

Everything the catalog says is still up, at its mean altitude (200 km on the left to 1,500 km on the
right) and its inclination (0 at the bottom to 105 degrees at the top). Payloads are white, rocket
bodies orange and debris red. The bright white streaks are megaconstellation shells: Starlink at
43, 53, 70 and 97.6 degrees, and OneWeb at 1,200 km and 87.9. The band slanting across the top is
**sun-synchronous orbit**, where the inclination has to rise with altitude for the orbit to keep
pace with the Sun. The red lines near 800 km are debris that has stayed close to where its parent
broke up: the Fengyun-1C test at 98.6 degrees, and Cosmos 2251 and Iridium 33 at 74 and 86.4.
This one reads `celestrak_satcat`, because `celestrak_gp` collects only CelesTrak's `active` group:
working satellites, with essentially no debris or spent stages.

![every active orbit, seen from above the North Pole](images/orbits.png)

Every active satellite's orbit, drawn whole as an ellipse from its latest element set and seen
from above the North Pole. The low-orbit swarm, nine in ten of these, is the white disc in the
middle: at this scale 550 km is eleven pixels, and the orbits passing in front of the Earth
cover it entirely. Further out are the navigation constellations' rosettes at about 20,000 km, the
long Molniya and transfer ellipses, and the geostationary ring, which is one bright circle because
everything in it shares one orbit.

![satellites launched in the archive's window, climbing to their shells](images/climbing.png)

The history that only this dataset has. Every satellite launched in or shortly before the
archive's window is drawn as altitude against time from 2026-11-01, one line per object and one
colour per launch. Starlink batches fan upward from 270–350 km to their shells at 450–475 km, one
satellite at a time, on electric propulsion. Qianfan and Guowang climb higher and more slowly,
above 800 km.

## Being a good citizen

CelesTrak is one person's service under heavy load, and the usage policy is enforced with a
firewall. Three rules are built into the loader rather than left to the operator:

- **Nothing is fetched twice inside its update window.** GP data is recomputed every two hours, so a
  file younger than that is reused from disk rather than requested again. Re-running `populate` by
  hand costs CelesTrak nothing.
- **Any response that is not 200 stops the run.** A 403 means we are over a limit, a 301 or 404
  means the URL is outdated, a 50x means the server is struggling. The policy asks for an immediate
  stop and a human, and retrying into any of them is how an IP address ends up blocked.
- **Six hours, not two.** Two hours is the floor CelesTrak permits; six is what a satellite's
  elements are actually worth, and it is three times less load.

I ran into the enforcement while building this: the Active list came back 403 because I had fetched
it twenty minutes earlier during research. The guard above is the fix.

```bash
./celestrak/populate/run.sh
```
