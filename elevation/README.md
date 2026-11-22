# elevation — the height of every point on Earth

A complete bare-earth elevation model of the planet at one arc-second — about 30 m at the
equator — pole to pole, including the sea floor. 2,332,800 rows, each a 600×600 square of ground
holding its 360,000 heights as plain signed metres. No decoder, no projection library, nothing to
stitch: the numbers are in the row.

- Source: [Terrain Tiles](https://registry.opendata.aws/terrain-tiles/) on AWS Open Data, the
  Mapzen/[Tilezen](https://github.com/tilezen/joerd) composite, read from the `skadi` directory
  (raw `.hgt`)
- License: open, but **attribution is required** by several contributing providers — reproduced
  verbatim in [`LICENSE-terrain-tiles.txt`](LICENSE-terrain-tiles.txt)
- Size: 64,800 one-degree tiles loaded (of 65,341 published), 189 GiB gzipped in, ~200 GiB stored

## Tables

| Table | Rows | Description |
|---|---|---|
| `elevation_tiles` | 2,332,800 | one 600×600 square: 360,000 heights in metres, its bounds and its statistics |
| `elevation_files` | 64,800 | one per source tile — the ledger a 189 GiB download resumes from |

## This is not SRTM, though it contains it

The user-visible difference is that it does not stop. Tilezen composites **fourteen** elevation
models into one seamless surface:

| | |
|---|---|
| SRTM | land between roughly 60°N and 56°S, 30 m |
| GMTED2010 | globally, coarser, outside that band |
| ArcticDEM | everything above 60°N — Alaska, Canada, Greenland, Iceland, Norway, Russia, Sweden |
| 3DEP | United States, 10 m (3 m in places) |
| EU-DEM | most of Europe, 30 m |
| CDEM | Canada, 20–400 m depending on latitude |
| ETOPO1 | **ocean bathymetry**, 1 arc-minute, globally |
| national models | UK 2 m, Austria 10 m, Norway 10 m, New Zealand 8 m, Australia 5 m coastal, Mexico |

So the mid-Pacific reads −4,550 m rather than nothing, Svalbard at 80°N has data where SRTM
stops, and **the real resolution of a given pixel depends on which model covered it**. `tile` is
the key to the provenance: Tilezen publishes a [footprints
database](https://s3.amazonaws.com/elevation-tiles-prod/docs/footprints.geojson.gz) naming the
source images per area.

## The array is the file

`.hgt` is the friendliest raster format there is — **no header at all**, just big-endian signed
16-bit metres, row-major from the north-west corner. So:

```sql
-- The height at (row, col) of a square, row counting south from the top.
SELECT elevation[row * 600 + col + 1] FROM datasets.elevation_tiles WHERE tile = 'N27E086'
```

and that pixel's centre is at `north - row / 6000` degrees latitude, `west + col / 6000`
longitude.

**The source overlaps itself twice over and this table does not**, so summing over it counts
every point on Earth exactly once.

- *Within a tile*: a `.hgt` is 3601×3601 and covers a whole degree inclusive of both edges, so
  its last row **is** its northern neighbour's first row. Each tile contributes its unique
  3600×3600, cut into thirty-six 600×600 squares.
- *Across the grid*: the mirror indexes tiles by south-west corner from −90/−180 through
  +90/+180 — 181 bands of 361, one of each too many. `N90*` would cover latitude 90 to 91, which
  is not a place, and `*E180` covers the same ground as `*W180`. Both are skipped, leaving
  180×360 tiles.

`Delta(2), ZSTD(3)` on the array is what makes this affordable: neighbouring heights differ by a
metre or two, so the column compresses about **8×** against the raw samples where the default
codec manages 1.6×.

## −32768 is a void, and in this composite it never happens

Not one pixel of −32768 in 839.8 billion. SRTM alone is full of voids, mostly where its radar
failed on steep terrain, but Tilezen fills every gap from another model — so `void_pixels` is 0
everywhere, which is worth knowing before writing a void-handling branch nobody needs. The
composite also carries isolated corrupt samples:
`N14E145` over the Mariana Trench has **977 pixels of 32767** in a tile whose real range is
−4,340 to 496 m, and single pixels elsewhere read 22,768 m or −21,068 m.

So **`elevation` is the source, sample for sample** — nothing is cleaned out of it — and the
summary columns describe only plausible heights, taken over values in [−12000, 9000]:

| column | meaning |
|---|---|
| `min_m`, `max_m`, `mean_m` | over plausible values only |
| `void_pixels` | exactly −32768 — **0 everywhere** |
| `anomalous_pixels` | outside the band but not a void — 181,409 pixels in 330 of 2,332,800 squares |

**That filter cannot catch everything**, and `min_m`/`max_m` should be read with that in mind: a
global threshold cannot tell 8,774 m in Nepal, which is real, from 8,774 m in the Philippines,
which is not — and the latter is in `N01E122`, a tile whose mean is −2,585 m because it is mostly
the Celebes Sea and which has exactly **two pixels above 3,000 m in 12.97 million**. The extremes
of a composite of fourteen models include its seams. For anything that turns on a single pixel,
check it against its neighbourhood; for anything aggregate, `mean_m` over 360,000 samples is not
measurably moved by one of them.

**The artifacts are where you would guess.** 180,537 of the 181,409 anomalous pixels are in
*coastal* squares — the seam, where a terrestrial model has to be stitched to ETOPO1 bathymetry.
The places this composite disagrees with itself are the places two models meet.

This is not hypothetical. `WHERE max_m > 8000 ORDER BY max_m DESC` puts a square off the coast of
Western Australia first and **Everest eighth**. Adding `AND mean_m > 3000` — real high ground is
surrounded by high ground — returns the Himalaya and the Karakoram and nothing else, which is
correct. `queries/02` does it both ways.

## Drawing it

```bash
clickhouse client --database datasets --queries-file elevation/queries/06_the_world.sql       > world.png
clickhouse client --database datasets --queries-file elevation/queries/07_render_one_square.sql > relief.png
```

![the world, drawn from one row per pixel](images/world.png)

The whole planet, **from the summary columns alone** — no height array is read. There are 360×6 =
2,160 squares of longitude and 180×6 = 1,080 of latitude, so a 2160×1080 canvas is exactly one
pixel per row of this table: the image *is* `mean_m` of 2.35 million rows, plotted where each
belongs. The ocean is coloured from real bathymetry rather than filled flat, which is why the
mid-ocean ridges and the trenches show.

![Everest and the Khumbu, shaded relief](images/everest.png)

One 600×600 square — eleven kilometres of the Khumbu — at one pixel per sample, lit from the
north-west. A hypsometric tint alone makes a mountain range look like a stain; what makes relief
legible is lighting it, and the slope is just the difference between a pixel and its neighbours.

## Loading

```
elevation/populate/run.sh      # about an hour
```

A latitude band is the unit of work: 360 tiles, ~1 GiB of download and 12,960 rows, 180 bands.
`elevation_files` records every tile, so a band whose tile count already matches the mirror is
skipped and a band that failed half way is redone whole.

The blob never reaches the `ARRAY JOIN`. Thirty-six rows have to come out of each tile, and the
obvious spelling — `ARRAY JOIN range(36)` with `raw_blob` still in scope — replicates a 26 MB
blob thirty-six times per tile. Instead the inner query builds the thirty-six squares as one
`Array(Array(Int16))` — the same 12.96 million samples, just grouped — and only that is unnested.

## See also

- [`kontur_population`](../kontur_population/) — where people are, on a comparable global grid
- [`hls_crops`](../hls_crops/) — what is growing on the land this measures the height of
- [`usgs_earthquakes`](../usgs_earthquakes/) — why the height changes
