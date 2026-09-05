# Foursquare Open Source Places

Over 100 million points of interest (shops, restaurants, parks, playgrounds, monuments, ...) with names,
addresses, coordinates, categories, opening/closing dates and social media handles, from Foursquare's
open data release (Apache 2.0).

- Source: https://docs.foursquare.com/data-products/docs/access-fsq-os-places (`s3://fsq-os-places-us-east-1/release/dt=<date>/`)
- Updates: weekly check, rebuild when a new monthly release appears
- Visualization: the "Places" layer of https://adsb.exposed/

## Tables

| Table | Rows | Description |
|---|---|---|
| `foursquare_places` | 100 M+ | One row per place; `category` (alias) is the first category label |
| `foursquare_categories` | 1.5 k | Category taxonomy |

## Example queries

See [`queries/`](queries/).
