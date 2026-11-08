# Kontur population — global population density as 33 million H3 hexagons

Global population density as 33 million H3 hexagons (resolution 8, about 0.7 km2 each) from the
[Kontur Population](https://data.humdata.org/dataset/kontur-population-dataset) dataset (CC BY 4.0), which
combines satellite imagery, building footprints and census data. Each hexagon is stored at its centroid with
the H3 index (as hex string and as UInt64 for the H3 functions).

- Source: https://geodata-eu-central-1-kontur-public.s3.eu-central-1.amazonaws.com/kontur_datasets/kontur_population_20231101.gpkg.gz
- Raw GeoPackage mirrored at `raw/kontur_population/`
- Updates: none (re-run populate with `KONTUR_VERSION=<yyyymmdd>` for a new release)

## Tables

| Table | Rows | Description |
|---|---|---|
| `kontur_population` | 33 M | Hexagon centroid, population, H3 index |

## Example queries

See [`queries/`](queries/).
