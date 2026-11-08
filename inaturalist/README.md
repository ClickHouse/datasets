# iNaturalist observations — hundreds of millions of citizen-science wildlife records

Wildlife observations from [iNaturalist](https://www.inaturalist.org/), the citizen-science platform: hundreds of
millions of georeferenced sightings with the identified taxon, observation date, quality grade and observer,
from the iNaturalist Open Data export on AWS.

- Source: https://registry.opendata.aws/inaturalist-open-data/ (`s3://inaturalist-open-data/observations.csv.gz`, `taxa.csv.gz`; monthly)
- License: CC0 / CC-BY / CC-BY-NC per observation (photos have their own licenses)
- Updates: weekly check, rebuild when the export changes

## Tables

| Table | Rows | Description |
|---|---|---|
| `inaturalist_observations` | 250 M+ | One row per observation with the resolved taxon name |
| `inaturalist_taxa` | 1.4 M | Taxonomy |

## Example queries

See [`queries/`](queries/).
