# Ship positions — every vessel in US coastal waters, as AIS broadcast it

Automatic Identification System messages of vessels in United States coastal waters, collected by the US Coast
Guard and published by NOAA/BOEM MarineCadastre: position, speed, course, heading, navigation status and vessel
attributes, one file per day since 2018 (billions of messages). This is the historical part of the "Ships" layer of
https://adsb.exposed/ (the live AISHub feed used there requires membership and is not included).

- Source: https://marinecadastre.gov/ais/ (`https://coast.noaa.gov/htdata/CMSP/AISDataHandler/<year>/AIS_<yyyy>_<mm>_<dd>.zip`); public domain
- Raw daily zips mirrored at `raw/ais/marinecadastre/<year>/`
- Updates: daily check (published with a delay of weeks to months)

## Tables

| Table | Rows | Description |
|---|---|---|
| `ais_positions` | billions | One row per AIS message |

## Example queries

See [`queries/`](queries/).
