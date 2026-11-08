# JPL Horizons spacecraft trajectories — where 276 spacecraft went, Mariner 2 onwards

Where every spacecraft went. **276 of them**, from Mariner 2 leaving for Venus in 1962 to the ones
still cruising, sampled once a day across the whole span JPL's navigation teams have reconstructed.

- Source: <https://ssd.jpl.nasa.gov/horizons/> (NASA/JPL Solar System Dynamics)
- Coverage: each spacecraft's full reconstructed trajectory, up to the day of loading
- Updates: daily, appending only the new tail
- License: US Government work, not subject to copyright. Credit NASA/JPL-Caltech.

## Tables

| Table | Rows | Description |
|---|---|---|
| `jpl_horizons_spacecraft` | 276 | one spacecraft: its Horizons id and the window Horizons will answer for |
| `jpl_horizons_vectors` | ~1 M | one spacecraft at one instant: position and velocity relative to the solar system barycentre |

## Horizons is a calculator, not a file

Everything else in this collection mirrors something that exists. Horizons does not publish a
dataset — it integrates an ephemeris on demand, for whatever body, centre, frame and step size you
ask for. So the loader had to *decide what to ask*, and those decisions are the dataset:

- **Every spacecraft**, meaning every negative id in Horizons' major-body list.
- **Once a day**, across each craft's whole span.
- **Relative to the solar system barycentre**, in the ecliptic frame of J2000, in km and km/s.

Change any of those and you get a different, equally valid dataset. `HORIZONS_CENTER` and
`HORIZONS_STEP` are the knobs.

## What daily sampling is and is not for

It draws an **interplanetary trajectory** well: a cruise, a gravity assist, a spiral out to Jupiter,
Voyager 1 receding forever.

It says **nothing useful about an orbiter**. A spacecraft going round Mars every two hours, sampled
once a day, is sampled once per twelve orbits at an arbitrary phase — the points are real but the
sequence is noise. For that, query Horizons directly at the step size the question needs. This table
is the shape of the journey, not the shape of the orbit.

```sql
-- Voyager 1 receding, in au, one row a year
SELECT toYear(time) AS year, round(avg(sqrt(x*x + y*y + z*z)) / 1.495978707e8, 2) AS au
FROM jpl_horizons_vectors WHERE spkid = -31 GROUP BY year ORDER BY year;
```

## Predictions are excluded

Horizons will happily integrate Voyager 1 to 2100 and JWST to 2031, because the navigation teams
publish predicted segments alongside reconstructed ones. `jpl_horizons_vectors` stops at the day it
was loaded. A table that silently mixed seventy years of extrapolation in with tracked positions
would be worse than one that stops at the present.

`jpl_horizons_spacecraft` keeps the true window, so you can see how much further Horizons would go —
and `ephem_stop` being in the future is exactly that.

## Notes

- `time` is **TDB**, barycentric dynamical time, not UTC. Horizons works in it and converting would
  lose precision for no gain. It differs from UTC by around a minute and grows.
- Each craft's window is found by asking Horizons for an instant it cannot answer: the refusal names
  the bound exactly (`No ephemeris for target "Voyager 1 (spacecraft)" prior to A.D. 1977-SEP-05
  13:59:24.3830 TDB`). The object-data block also describes the trajectory, but in prose that
  differs per mission — Cassini has a nine-row segment table, Voyager two paragraphs, JWST none at
  all — whereas the refusal is one sentence in one format for every target.
- The window is entered a day at each end. It is given to the second, and asking from midnight of
  the start date is asking for an instant before the ephemeris exists, which Horizons refuses
  outright — losing the whole spacecraft rather than one day of it.
- A few of the 276 are boosters and impactors rather than spacecraft (`Chang'e_3_booster`, `LCROSS
  Centaur Impactor`), and one is listed with a designation and no name at all.

## Being a good citizen

JPL's [fair use policy](https://ssd-api.jpl.nasa.gov/doc/) allows **one request at a time**, so this
loader is strictly serial and takes about an hour for a full load — three requests per spacecraft,
two to find the window and one for the vectors. The daily update asks only for each craft's new
tail, because re-fetching sixty years of Voyager every night is exactly the redundant request the
policy asks us not to make.

```bash
./jpl_horizons/populate/run.sh
```
