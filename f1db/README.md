# Formula One — every race, driver, lap and pit stop since 1950

Every world-championship race since the first one at Silverstone in May 1950: 1,172 races,
27,709 car-races, who was driving, what they qualified, where they finished and why they
stopped. From [f1db](https://github.com/f1db/f1db), a community project that rebuilds the whole
history from scratch on every release.

- Source: [f1db releases](https://github.com/f1db/f1db/releases), the `f1db-csv.zip` asset —
  4.5 MB, 26 MB of CSV
- Coverage: **1950 to the current season**, every championship round
- Updates: weekly, Tuesdays — f1db cuts a release after each race weekend
- License: **CC BY 4.0**

## Tables

| Table | Rows | Description |
|---|---|---|
| `f1db_races` | 1,172 | one race: circuit, date, distance, and whether it decided a title |
| `f1db_race_results` | 27,709 | one car in one race: grid, finish, laps, gap, why it retired |
| `f1db_qualifying_results` | 27,127 | one car in one qualifying session |
| `f1db_pit_stops` | 22,698 | every recorded stop, which in practice means 1994 onwards |
| `f1db_drivers` | 920 | everyone who has entered a championship race, with career totals |
| `f1db_constructors` | 187 | every chassis builder, with career totals |
| `f1db_circuits` | 78 | every circuit, with coordinates |
| `f1db_driver_standings` | 1,682 | the drivers' championship at the end of each season |
| `f1db_constructor_standings` | 721 | the constructors' championship, which only exists from 1958 |

## A position is not always a number

`position_number` is null whenever the car did not take a classified finish, and the reason is
in `position_text`: `DNF`, `DNQ`, `DNS`, `DSQ`, `NC`. Roughly a third of all race results in the
1950s are one of these. Order by `position_display_order`, which is always set and always
ranks the way a results sheet does, and read `position_number` only when you mean finishers:

```sql
WHERE position_number IS NOT NULL     -- classified finishers only
```

## Nine tables of the forty-seven

The release carries 47 CSVs. The nine here are the races, the sessions worth having and the four
entity tables they point at; the rest is reference data that matters if you are rebuilding f1db
itself — continents, chassis part numbers, engine model names, which drivers are related to each
other. Add one by naming it in `f1db_tables` in [`lib.sh`](lib.sh): the column mapping is derived
from the CSV header, so nothing else has to be written down.

## Every release restates everything

f1db does not publish increments. A correction to a 1952 grid position arrives in the same zip as
last Sunday's race, so every table is replaced whole on every run and there is no ledger. That is
also why the update is the same script as the populate.

## Pit stops start in 1994

`f1db_pit_stops` holds nothing before 1994 — not because the stops did not happen, refuelling
having been reintroduced that same season, but because nobody published them in a form anyone
has since recovered. Check `min(year)` before drawing a trend through it.

## See also

- [`tennis`](../tennis/) — the other sport in the collection, and the other one where the
  interesting column is the one that is empty
