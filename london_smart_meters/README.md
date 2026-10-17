# Low Carbon London — 167 million half hours of what London households actually did

Half-hourly electricity consumption for 5,567 London households between November 2011 and
February 2014, from the UK Power Networks trial that put a thousand of them on a dynamic
time-of-use tariff and left the rest on a flat rate.

- Source: [London Datastore](https://data.london.gov.uk/dataset/smartmeter-energy-use-data-in-london-households)
  — one 795 MB zip, no credentials
- Coverage: 2011-11-23 to 2014-02-28, half-hourly
- Updates: checked weekly, expecting nothing — the trial ended in 2014
- License: CC BY 4.0

## Tables

| Table | Rows | Description |
|---|---|---|
| `london_smart_meters` | ~167 million | one half hour of one household, in kWh |
| `london_smart_meters_tariff` | 17,520 | which price band was in force, every half hour of 2013 |
| `london_smart_meters_files` | 168 | the load ledger: one row per CSV in the archive |

## Why this one

Everything else in this collection measures electricity at the level of a grid — a balancing
authority in [`eia930`](../eia930/), a country in [`energy_charts`](../energy_charts/). This
measures it at the level of a kettle.

That resolution is where the arguments about the future of electricity are actually settled.
Whether a street needs a thicker cable when four neighbours buy electric cars, whether a heat pump
moves a household's peak or just raises it, whether people respond to a price signal at all —
none of those questions can be asked of a national total, and almost no household-level data is
public, because it is the most personal telemetry most people generate. This dataset is public
because a trial participant consented and a regulator required the result to be published.

```sql
-- The shape of a London day: the overnight trough, the breakfast shoulder, and the evening peak
-- the whole British generation fleet is built to meet.
SELECT formatDateTime(time, '%H:%M') AS clock, round(avg(kwh), 4) AS mean_kwh
FROM datasets.london_smart_meters
WHERE kwh IS NOT NULL
GROUP BY clock ORDER BY clock;
```

More in [`queries/`](queries/): the coincidence factor measured rather than assumed, the spread of
annual consumption across households, the coldest March in fifty years day by day, and how much
of a house never turns off.

## It is an experiment, not a survey

About 1,100 of these households were put on a **dynamic time-of-use tariff** for the whole of
2013: Low, Normal or High, announced a day ahead. The rest stayed on a flat rate. `tariff` is
which arm a household was in, and `london_smart_meters_tariff` is the schedule the ToU arm saw.

So the flat-rate households are a **control group**: whatever happened to their consumption in a
High half hour was the weather and the time of day, not the price. The difference between the two
arms is the point of the dataset, and [`queries/02`](queries/02_tariff_response.sql) is it in one
join. The monitor asserts that the effect is still there, which is also the strongest check that
the two tables line up at all.

The ToU households are therefore **not a random sample of London**, and neither arm is a random
sample of Britain. Treat the absolute numbers as "5,567 households that volunteered", not as a
national average.

**The prices are not in the file.** The source gives the band and not the pence per kilowatt hour,
so neither does this table. The project's own reports give the three price points; they are not
repeated here, because a number this table asserts should be a number this table was given.

## No Acorn, despite the description

The portal's description says the data includes "CACI Acorn group" — the socio-economic
classification of each household. **The published files do not contain it.** Both the full CSV and
the partitioned one have exactly four columns: household, tariff arm, timestamp, kilowatt hours.
Nothing here invents the fifth.

## Export seams

Every 31 days, at 00:00, one reading per household appears **twice** — byte for byte identical,
value included. Twenty-one such rows per household over the trial, about 0.07% of the published
lines. They are the publisher stitching monthly extracts together, not two measurements, and the
loader removes them with `SELECT DISTINCT`.

What `DISTINCT` cannot remove is a household-timestamp with two *different* values, and resolving
one of those by picking a side is not a loader's job. So such a pair would survive the load, and
the monitor asserts that no household-timestamp appears twice — a real conflict fails loudly
rather than being quietly decided.

## A gap is not a zero

The source writes the string `Null` where a meter did not report — about one reading in thirty
thousand. `kwh` is `Nullable(Float32)` and those stay `NULL`. A half hour of no consumption and a
half hour of no reading are different facts about a house, and they become the same fact the
moment you store the second as the first.

## The CSVs are awkward in three ways

CRLF line endings. A leading space on every value (`, 0.055 `). And a header whose fourth column
is literally `KWH/hh (per half hour) `, trailing space included — which means reading them as
`CSVWithNames` with a structure override matches **nothing** and returns a table of empty strings
rather than an error, because ClickHouse matches those columns by name. Reading as `CSV` with
`input_format_csv_skip_first_lines=1` and naming the columns by position sidesteps all of it.

The timestamps are `YYYY-MM-DD HH:MM:SS.0000000`; the seven trailing zeros are noise. They are
built with `makeDateTime` from fixed offsets rather than `parseDateTimeBestEffort`, which returns
a `DateTime32` and therefore *saturates* — the trap that cost this collection a 59-row correction
in [`rir_delegations`](../rir_delegations/).

## Partitioned by household, mostly

The archive's 168 files hold about 35 consecutive household ids each, in ascending order. That
makes a file a clean unit of work, the load an append rather than a replace, and an interrupted
run resumable from the ledger.

*Mostly*, because the split is on a round million rows rather than on a household: **one household
straddles each of the 167 boundaries**, with part of its history in one file and the rest in the
next. They are split by time, not duplicated — the monitor checks the whole table and finds no
household-timestamp twice — but it does mean the ledger's household counts sum to 5,733 against
the table's 5,566, and the reconciliation allows for exactly that.

## Loading

```
london_smart_meters/populate/run.sh      # 795 MB down, 167 M rows up
```
