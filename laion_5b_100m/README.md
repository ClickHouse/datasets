# LAION-5B (100 M subset) — image-text pairs with 768-dimension CLIP embeddings

100 million image-text pairs from [LAION-5B](https://laion.ai/blog/laion-5b/) with 768-dimensional
CLIP ViT-L/14 image embeddings, image URLs, captions, sizes, licence and NSFW flags. Suitable for sizing
and benchmarking vector search at scale (about 300 GB of vectors). No vector index is built on this table:
brute-force search over 100 M vectors takes a few seconds on a large server.

- Source: https://clickhouse-datasets.s3.amazonaws.com/laion-5b/ (Parquet, 10 files); original: https://the-eye.eu/public/AI/cah/laion5b/
- Updates: none

## Tables

| Table | Rows | Description |
|---|---|---|
| `laion_5b_100m` | 100 M | id, url, caption, metadata, `vector` Array(Float32) of 768 elements |

## Example queries

See [`queries/`](queries/).
