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
| `celestrak_gp` | grows ~17 k/day | one element set for one object at one epoch: `mean_motion`, `eccentricity`, `inclination`, `bstar` and the rest of the SGP4 mean elements |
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
