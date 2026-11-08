# GBIF species occurrences — where every recorded organism has been seen

2.8 billion georeferenced records of the Global Biodiversity Information Facility: observations and specimens of
plants, animals, fungi and microorganisms with taxonomy, date, location and basis of record. Only records
licensed CC0 or CC-BY are included (the CC-BY-NC subset is excluded).

- Source: https://registry.opendata.aws/gbif/ (`s3://gbif-open-data-us-east-1/occurrence/<snapshot>/occurrence.parquet/`, monthly)
- Updates: monthly rebuild when a new snapshot appears
- Attribution: GBIF.org; each record's `license` column carries its license

## Tables

| Table | Rows | Description |
|---|---|---|
| `gbif_occurrences` | 2.8 B | One row per occurrence record |
| `gbif_occurrences_sample10` | 10% | Random sample |

## Example queries

See [`queries/`](queries/).
