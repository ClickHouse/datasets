# usa_structures — every building in America over 450 square feet

131,779,493 building outlines, traced by Oak Ridge National Laboratory for FEMA from 1.1
petabytes of imagery. Unlike a raw model output these carry the attributes a responder needs:
what the building is for, how tall it is, the ground elevation at its lowest corner, and the
street address.

- Source: the [Source Cooperative mirror](https://source.coop/wherobots/usa-structures) of
  [FEMA USA Structures](https://gis-fema.hub.arcgis.com/datasets/fedmaps::usa-structures/about)
- Coverage: all 50 states, DC and the territories
- License: CC BY 4.0 / US government work
- Updates: reload when ORNL issues a new release

## Tables

| Table | Rows | Description |
|---|---|---|
| `usa_structures` | 131,779,493 | one building: outline, occupancy, height, address, elevation |

## The footprint is a MultiPolygon, and here that matters

Most buildings are a single ring, but **0.8% have holes** — courtyards, light wells, the gap
inside a ring-shaped block — and 0.07% are genuinely several pieces under one record. Keeping
only the outer ring, as [`microsoft_buildings`](../microsoft_buildings/) does, would silently
fill in every courtyard in the country, and the error is largest exactly where it matters most:
the big institutional buildings that are mostly courtyard. `queries/05` shows the difference.

When the outer ring is all you want, it is `footprint[1][1]`.

## Occupancy is a guess with its method attached

`occupancy` is one of nine classes, and `validation_method` records how it was reached — from a
parcel database, from the imagery, or not at all. **"Unclassified" is not a small residue**: ORNL
assigns a class only where the evidence supports one, so this column is as much a map of which
counties keep good property records as of what the buildings are. `queries/01` shows the split.

## Ground elevation, not roof height

`elev_high` and `elev_low` are the *adjacent ground* at the building's highest and lowest
corner. A flood model wants `elev_low`. `height` is the structure itself. They are different
measurements of different things and the names are easy to misread.

## Areas are given twice

`area_m2` and `area_sqft` are the same measurement in two units, exactly convertible. Both are
the source's own columns, and the pair is what the monitor uses to notice a load that shifted a
column along — 1 m² = 10.7639 sq ft, asserted on every row that has both.

## Loading

```
usa_structures/populate/run.sh      # about five minutes
```

The mirror holds the country as eleven GeoParquet parts of ~1.7 GB. (The other two directories
are an 84 GB pmtiles pyramid and an Iceberg copy of the same rows — neither is what a table
wants.) Each part is loaded, counted against the row count the file itself reports, and
recorded, so an interrupted run resumes at the part it reached. A few thousand records carry no
coordinates and are dropped; the loader refuses a part that loses more than 1%.

## See also

- [`microsoft_buildings`](../microsoft_buildings/) — 1.4 billion footprints worldwide, outer ring only, no attributes
- [`overture`](../overture/) — buildings among much else, globally
- [`uk_postcodes`](../uk_postcodes/) — the equivalent address geography for Britain
