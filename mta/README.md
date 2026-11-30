# MTA — New York's subway, buses, commuter rail, bridges and tunnels

The Metropolitan Transportation Authority's operational open data: hourly subway and bus ridership by
station, route and fare type since 2017; the modelled origin-destination matrix of the subway; every scheduled
stop of every subway train and bus since 2021; turnstile audits back to 2010; LIRR train occupancy car by car;
commuter rail ticket sales; hourly crossings of the MTA's bridges and tunnels; vehicles entering the congestion
pricing zone every ten minutes; service alerts since 2012; customer feedback; and the stations, stops and route
shapes they all refer to. About 3.3 billion rows.

- Source: the MTA's datasets on [data.ny.gov](https://data.ny.gov/browse?Dataset-Information_Agency=Metropolitan+Transportation+Authority)
  (Socrata), read through the SODA API. Each table's comment names its datasets; a series the MTA splits into
  one dataset per year or period (hourly ridership 2017-2019, 2020-2024, since 2025) is one table here.
- The turnstile files of 2010-2024 come from the Internet Archive's captures of
  `web.mta.info/developers/data/nyct/turnstile/`, which the MTA has taken down; see below.
- Terms: [OPEN-NY Terms of Use](https://data.ny.gov/download/77gx-ii52/application%2Fpdf) — any lawful use, no
  attribution or share-alike requirement. Data provided by the Metropolitan Transportation Authority.
- Raw turnstile files mirrored at `raw/mta/turnstile/`.
- Updates: daily. Only datasets whose `rowsUpdatedAt` moved are counted again, and only months whose row count
  changed are reloaded — usually the current month of the hourly series.

## Tables

| Table | Rows | Description |
|---|---|---|
| `mta_subway_hourly_ridership` | 227 M | Subway entries per station complex, hour, payment method and fare class, Feb 2017 on |
| `mta_bus_hourly_ridership` | 889 M | Bus boardings per route, hour, payment method and fare class, Jan 2017 on |
| `mta_subway_od_ridership` | 671 M | Estimated average riders per origin, destination, day of week and hour, per month, 2021 on |
| `mta_subway_schedules` | 471 M | Every scheduled stop of every subway train per service date, 2021 on |
| `mta_bus_schedules` | 740 M | Every scheduled stop of every bus trip per schedule date, 2021 on |
| `mta_subway_turnstiles` | ~150 M | Turnstile register audits every four hours, May 2010 – Nov 2024 |
| `mta_bus_stop_ridership` | 105 M | Estimated average boardings per stop, route, direction, day of week and hour, per month, 2024 on |
| `mta_bus_segment_speeds` | 22 M | Average travel time and speed between timepoints per route, direction, day of week and hour, 2023 on |
| `mta_bridge_tunnel_crossings` | 14 M | Hourly crossings per facility, direction, payment method and vehicle class, 2019 on |
| `mta_bridge_tunnel_reconciled_crossings` | 22 M | Hourly reconciled crossings with transaction type and revenue, 2019-2024 |
| `mta_bridge_tunnel_hourly_traffic` | 2.4 M | Hourly traffic per toll plaza and direction, 2010-2025 |
| `mta_congestion_zone_entries` | 7 M | Vehicles entering the Congestion Relief Zone per 10 minutes, entry point and class, 2025-01-05 on |
| `mta_railroad_ticket_sales` | 38 M | LIRR and Metro-North tickets sold per day, channel, type, origin and destination, 2023 on |
| `mta_lirr_occupancy` | 8 M | Passengers in each car of each LIRR train leaving each stop, 2024 on |
| `mta_customer_feedback` | 1.7 M | Complaints, commendations and requests, 2018 on |
| `mta_service_alerts` | ~1 M | Service alerts for every agency, 2012 on |
| `mta_subway_station_monthly_ridership` | 50 k | Monthly entries per station complex, Feb 2017 on |
| `mta_daily_ridership` | 19 k | Daily riders or vehicles per mode, 2020 on |
| `mta_monthly_ridership` | 1 k | Monthly riders or vehicles per agency, 2008 on |
| `mta_subway_stations` | 496 | Subway stations of the GTFS feed: complex, lines, routes, structure, accessibility, coordinates |
| `mta_subway_station_complexes` | 32 | Complexes of more than one station |
| `mta_bus_stops` | 3.2 M | Bus stops per route and direction for every schedule pick since 2020, with validity dates |
| `mta_bus_routes` | 211 k | Bus route shapes (`MultiLineString`) for every schedule pick since 2021 |
| `mta_rail_stations` | 238 | LIRR and Metro-North stations |
| `mta_units` | | Ledger: every month of every dataset loaded, with the row count the source gave for it |

## Joining them

- **Station complexes.** `station_complex_id` in the ridership tables, the `*_station_complex_id` of the
  origin-destination table and `complex_id` in `mta_subway_stations` are the same id (as a string in the
  ridership tables, where the tramway is `TRAM1`/`TRAM2`). `mta_subway_stations.gtfs_stop_id` is the
  `gtfs_stop_id` of `mta_subway_schedules`, without the N/S platform suffix.
- **Bus stops and routes.** `stop_id` and `route_id` are shared by the schedules, the stop ridership, the
  segment speeds (`timepoint_stop_id`) and `mta_bus_stops`. Stops and shapes are versioned per schedule pick;
  pick the version in effect with `valid_from <= d AND valid_to >= d`.
- **Bridges and tunnels.** `facility_id` joins the two crossing tables; `mta_bridge_tunnel_hourly_traffic` uses
  the older plaza numbering.

## Things to know

- **Time.** Every timestamp is New York wall-clock time, stored as `DateTime('America/New_York')`, except
  `mta_bridge_tunnel_crossings.transit_timestamp`, which that dataset gives in UTC (its `date` and `hour` are
  local). The hourly series have no 02:00 on the day clocks go forward and a single 01:00 on the day they go
  back, which holds both hours.
- **Ridership counts entries.** Subway ridership is turnstile entries — MetroCard swipes and OMNY taps — not
  trips and not exits; a free transfer counts as an entry and is also counted in `transfers`. Bus ridership
  misses cash fares and fare evasion. The origin-destination and bus stop tables are models fitted to those taps,
  hence fractional averages.
- **Turnstiles.** `entries` and `exits` are cumulative registers. Take the difference from the previous audit
  of the same turnstile (`control_area`, `unit`, `scp`); registers reset, occasionally run backwards, and a few
  in 2010 are negative, so discard implausible differences. Files before 2014-10-18 had no station names; join
  on `unit` with a later file to name them. The MTA published one file a week from May 2010 to November 2024
  and has since removed them. The Internet Archive holds 739 of them, dated by the Saturday the week ends
  (`file_date`) except the first, 2010-05-05, and 2011-12-19, which stands in for 2011-12-17. Twenty-one weeks
  were never captured and are missing: 2010-05-29; 2023-01-28, 02-04, 03-11, 04-01, 04-29, 05-27, 06-10, 06-24,
  07-08, 07-15, 09-09, 09-30, 10-21 and 12-02; 2024-06-15, 06-22, 09-14, 09-21, 10-26 and 11-02. Where the Archive
  holds different captures of one file, the loader takes the one most captures agree on and checks the bytes
  against its digest — one capture of 2014-10-18 is cut off at 1 MB. The files themselves carry a few broken
  records, which are dropped and logged: audits cut off before their exits register (thousands of door-alarm
  audits of unit R521 in spring 2012, one line of 2014-12-06), and lines that do not parse (ten junk lines
  opening 2012-07-14).
- **Schedules** are the timetables planned for each date as of their schedule pick, not what ran.
- **Service alerts** come from two datasets with different conventions: until March 2020 an alert has a
  `status_id` and the agencies are `Subway` and `Bus`; from April 2020 it has `alert_id`, `event_id` and
  `update_number`, and the agencies are `NYCT Subway`, `NYCT Bus`, `LIRR`, `MNR` and `BT`. The MTA publishes
  them about three months in arrears.
- **Left out.** The MTA publishes about 205 datasets on data.ny.gov. The rest are monthly performance
  indicators, workforce, capital programme, finance and paratransit tables, mostly a few thousand rows each,
  plus the 2014-2022 turnstile copies (the original files are loaded instead) and `vxuj-8kew`, the wide form of
  `mta_daily_ridership`. The monitor fails when the MTA publishes a new year of a series loaded here.

## Example queries

See [`queries/`](queries/).
