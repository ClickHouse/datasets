# Amazon customer reviews — 151 million of them, 1995 to 2015, with the full text

151 million customer reviews of Amazon.com products written between 1995 and 2015: rating, votes,
headline and full text, product title and category. About 30 GB compressed in ClickHouse.

- Source: https://datasets-documentation.s3.eu-west-3.amazonaws.com/amazon_reviews/ (Parquet); originally the Amazon Customer Reviews dataset on AWS Open Data
- Updates: none

## Tables

| Table | Rows | Description |
|---|---|---|
| `amazon_reviews` | 151 M | One row per review; projection ordered by `helpful_votes` |

## Example queries

See [`queries/`](queries/).
