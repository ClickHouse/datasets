# Criteo 1 TB click logs — 24 days of ad traffic, the largest public click dataset

The largest public click prediction dataset: 24 days of display-advertising traffic sampled by
Criteo (about 4.4 billion rows, 1 TB uncompressed). Each row has a click label, 13 integer
features and 26 categorical features (hashed). The days are labelled 2000-01-01 .. 2000-01-24
(the real dates are not disclosed).

- Source: https://ailab.criteo.com/download-criteo-1tb-click-logs-dataset/ (`day_0.gz` .. `day_23.gz`)
- Updates: none

## Tables

| Table | Rows | Description |
|---|---|---|
| `criteo` | 4.4 B | One row per ad impression; categorical hex values stored as UInt32 |

## Example queries

See [`queries/`](queries/).
