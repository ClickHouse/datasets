# Flickr — 217 million geotagged photos, with their metadata

Every public Flickr photo that carries a position: 217,502,206 rows with coordinates, title,
description, tags, machine tags, license, view and favourite counts, the camera's original format,
and the URL of each size Flickr renders — from the 75-pixel square up to the original.

No pixels. This is the metadata; the `url_*` columns point at Flickr's own servers.

## Where it comes from

None of this is a Flickr export. The chain is worth knowing, because the license attaches at the
second step:

1. **[`bigdata-pw/Flickr`](https://huggingface.co/datasets/bigdata-pw/Flickr)** — a crawl of the
   Flickr API covering about 5.15 billion photos, published on Hugging Face under
   **ODC-BY**, the Open Data Commons Attribution License. (The repo is gated as of 2026-11-20.)
2. **[`do-me/Flickr-Geo`](https://huggingface.co/datasets/do-me/Flickr-Geo)** — that filtered to
   the **217,646,487** rows with a usable latitude/longitude pair, same license.
3. This table — step 2 projected to Web Mercator and sorted on a Morton curve by the pipeline
   behind [adsb.exposed](https://adsb.exposed/), which is where we copy it from. 217,502,206 rows
   survive, 144,281 fewer than the Hugging Face count.

**ODC-BY requires attribution** and nothing else: it permits commercial use and redistribution.
Attribute Flickr as the source of the data. Note that the license on the *metadata* and the
license on each *photograph* are different things — the latter is the `license` column.

## Tables

| Table | Rows | Description |
|---|---|---|
| `flickr_photos` | 217,502,206 | one row per geotagged photo |

## The `license` column

Flickr's numeric code, not a string:

| | |
|---|---|
| 0 | All Rights Reserved |
| 1–6 | Creative Commons: BY-NC-SA, BY-NC, BY-NC-ND, BY, BY-SA, BY-ND |
| 7 | No known copyright restrictions |
| 8 | United States Government Work |
| 9–10 | Public Domain Dedication (CC0) and Public Domain Mark |

## Null Island

235,293 photos — 0.11% of the table — sit at exactly latitude 0, longitude 0, in the Gulf of
Guinea where nothing is. They are GPS failures and unset defaults rather than a filtering
mistake: the filter that defines this dataset kept every row with a numerically valid pair, and
(0, 0) is numerically valid. Exclude them explicitly if you are mapping or clustering.

## Two things about the geometry

The table is sorted by `mortonEncode(mercator_x, mercator_y)` with `minmax` indexes on both, so a
bounding box reads only the granules that overlap it and a map tile is cheap.

Unlike the other geo tables here, `mercator_y` does **not** clamp latitude to the projection limit
of ±85.0511°. 951 photos are tagged beyond it, where Web Mercator has no finite answer. Keeping
the formula byte-identical to the source's is what lets the import be verified slice by slice
against it, and the alternative — clamping — would only move those 951 rows from one meaningless
position to another.

## Example queries

See [`queries/`](queries/).
