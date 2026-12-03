# Criteo 1 TB click logs — 24 days of ad traffic, the largest public click dataset

The largest public click prediction dataset: 24 days of display-advertising traffic sampled by
Criteo, 2015-02-15 .. 2015-03-10, 4.4 billion rows (1 TB as the original TSV). Each row is one ad
impression with a click label, 13 integer features (mostly counts) and 26 categorical features
(hashed into 32 bits). What the features mean is not disclosed. Clicks and non-clicks were
subsampled at different rates, so the click-through rate here (about 3%) is not Criteo's real one.

- Source: https://huggingface.co/datasets/criteo/CriteoClickLogs (Criteo's own republication as
  Parquet; the original `day_N.gz` download at storage.googleapis.com/criteo-cail-datasets has
  returned 403 since its billing account was closed)
- Updates: none

## License

**CC BY-NC-SA 4.0** — non-commercial, share-alike, attribution required. That is Criteo AI Lab's
license for the dataset ([`LICENSE-criteo.md`](LICENSE-criteo.md), full text in
[`CC4.0-BY-NC-SA.md`](CC4.0-BY-NC-SA.md)). This collection redistributes the data under those
terms; it does not change them. If you use it, credit Criteo AI Lab.

## Tables

| Table | Rows | Description |
|---|---|---|
| `criteo` | 4.4 B | One row per ad impression |

A missing feature is `NULL`, as in the source, which is not the same as `0` (most integer features
are counts and are often zero). `icat1` .. `icat26` are the source's eight-hex-character hashes as
numbers: `lower(leftPad(hex(icat1), 8, '0'))` gives the source's string back (`hex` of an integer
drops leading zero bytes). The original TSV release labelled the
days 0 .. 23; `date` is the real day, from the Parquet partitioning.

## Example queries

See [`queries/`](queries/).
