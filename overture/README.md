# Overture Maps buildings — the centroid of every building footprint on Earth

The centroid of every building footprint on Earth from the [Overture Maps Foundation](https://overturemaps.org/)
buildings theme (about 2.5 billion buildings), with class, subtype, height, number of floors and roof shape where
known. Each building is placed at the centre of its bounding box.

- Source: https://docs.overturemaps.org/ (`s3://overturemaps-us-west-2/release/<release>/theme=buildings/`, monthly releases)
- License: per source (ODbL and others), see Overture documentation
- Updates: weekly check, rebuild when a new release appears

## Tables

| Table | Rows | Description |
|---|---|---|
| `overture_buildings` | 2.5 B | One row per building |
| `overture_buildings_sample10` | 10% | Random sample |

## Example queries

See [`queries/`](queries/).
