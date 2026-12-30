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

## Drawing it

Five of the queries return a picture, with `FORMAT PNG`:

```bash
clickhouse client --database datasets --queries-file overture/queries/05_every_building_on_earth.sql > world.png
clickhouse client --database datasets --queries-file overture/queries/06_the_nile.sql                > nile.png
clickhouse client --database datasets --queries-file overture/queries/07_manhattan_skyline.sql       > skyline.png
clickhouse client --database datasets --queries-file overture/queries/08_berlin_by_class.sql         > berlin.png
clickhouse client --database datasets --queries-file overture/queries/09_what_is_known.sql           > known.png
```

![every building on Earth](images/world.png)

Every building on Earth, from the 10% sample. There is no coastline and no border in the data: the
continents are drawn by the buildings alone. The colour is the logarithm of the count.

![the Nile, drawn by the buildings of Egypt](images/nile.png)

The lower Nile, from the full table. The valley, the Fayum oasis, the delta with Cairo at its tip, and
the towns along the Suez Canal stand out from the desert.

![the skyline of Manhattan](images/skyline.png)

Manhattan from above the Hudson, with the Battery on the right and Central Park on the left. Each building
that has a height is a column at its place. The heights are real and drawn at twice their scale; the widths
are a guess, because the table has the centre of a building and not its outline.

![Berlin by the kind of building](images/berlin.png)

Berlin by `class`: apartments are orange, houses blue, huts and allotment houses green, garages and sheds
grey, workplaces magenta, and all the rest yellow. Buildings without a class are not drawn.

![where the attributes are known](images/known.png)

Where the attributes are known. Red is the share of buildings with a height, green is the share with a
class, and blue is the share with neither. **Check this before comparing countries**: most buildings in the
United States have a height, most in Norway have a class, and in India nearly all have neither.
