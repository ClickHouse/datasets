# ADS-B aircraft positions — every flight, as the aircraft themselves broadcast it

The dataset behind [adsb.exposed](https://adsb.exposed/): tens of billions of ADS-B position reports
(coordinates, altitude, speed, heading, squawk, aircraft type and registration, ...) broadcast by aircraft
and collected by community receiver networks. Two sources: the complete daily history of
[adsb.lol](https://www.adsb.lol/) since 2023 (30-50 million records per day, ODbL) and the samples that
[ADS-B Exchange](https://www.adsbexchange.com/products/historical-data/) publishes for the first day of each
month (about 1.2 billion records per day). The airplanes.live feed used by the website is private and not included.

- Source: https://github.com/adsblol/globe_history_2024 (and 2023, 2025, ...) releases; https://samples.adsbexchange.com/hires-traces/
- Raw archives mirrored at `raw/adsb/adsblol/` and `raw/adsb/adsbexchange/`
- Updates: every 6 hours (adsb.lol publishes a day 1-2 days later)
- Visualization: https://adsb.exposed/ (source: https://github.com/ClickHouse/adsb.exposed)

## Tables

| Table | Rows | Description |
|---|---|---|
| `planes` | 159,063,506,242 | All position reports; `mercator_x`/`mercator_y` are Web Mercator coordinates, the key is a Morton curve over them |
| `planes_sample10` | 15,900,908,236 | 10% sample, for fast queries |
| `planes_sample100` | 1,587,172,220 | 1% sample, for instant queries |

## What is and is not in it

The upstream pipeline collects a fourth feed, **airplanes.live**, which is 226 of its 385 billion
rows. We are not permitted to offer bulk access to it, so it is excluded here — the filter runs at
the source and those rows are never fetched. The `data_source` enum still lists the value, because
the schema is kept identical to the upstream one, but no row carries it.

The three that remain are `adsb.lol` (74.2 B, daily history since 2024-04), `adsbexchange` (37.8 B,
the first day of each month) and the empty string (47.1 B) — that last one is the 2022-02 to
2024-04 archive, loaded before the pipeline recorded a source at all.

## How it is loaded

`populate/run.sh` imports from the ClickHouse service the upstream pipeline writes to, in slices of
that table's own Morton sort key, rather than re-deriving the whole history from JSON traces —
which would be months of downloading. `update/run.sh` then keeps it current from the archives
directly, and `lib.sh` holds that path; it tracks the loaders in
[ClickHouse/marketing-etl](https://github.com/ClickHouse/marketing-etl) and the comments say which
of their hard-won fixes each part encodes.

## Example queries

See [`queries/`](queries/), including how to compute a map tile.
