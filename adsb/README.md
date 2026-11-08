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
| `planes` | 50 B+ | All position reports; `mercator_x`/`mercator_y` are Web Mercator coordinates, the key is a Morton curve over them |
| `planes_sample10` | 10% | Random sample for fast queries |
| `planes_sample100` | 1% | Random sample for instant queries |

## Example queries

See [`queries/`](queries/), including how to compute a map tile.
