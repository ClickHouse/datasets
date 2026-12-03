# DataComp CommonPool — 12.8 billion image-text pairs from Common Crawl

The candidate pool of the [DataComp](https://www.datacomp.ai/) benchmark at its largest scale:
image URLs with their alt-text captions, image sizes, two CLIP similarity scores and face boxes,
found in Common Crawl snapshots from 2014 to 2022.

- Source: [`mlfoundations/datacomp_xlarge`](https://huggingface.co/datasets/mlfoundations/datacomp_xlarge)
  on Hugging Face — all 23,874 Parquet files at revision `2ee99257ee8af28386835355897ce5da07cca010`
- Coverage: 12,799,001,169 image-text pairs
- Updates: none scheduled; the revision is pinned
- License: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) for the metadata. The images
  are not distributed, only their URLs, and each image keeps whatever rights its owner holds.

## Tables

| Table | Rows | Description |
|---|---|---|
| `datacomp` | 12.8 B | one pair: image host, URL, caption, size, CLIP B/32 and L/14 scores, face boxes, SHA-256 |
| `datacomp_files` | 23,874 | the load ledger: one row per Parquet file, with its row count |

## Notes

- **The sort key is `(domain, url)`**: `domain` is the image's host without `www.`, which for most
  images is a CDN (`i.pinimg.com`, `i.ytimg.com`), not the site of the page.
- **Not loaded:** the CLIP embeddings in the `.npz` file beside each Parquet file.
- **Why not the copy on our Cloud service.** It holds 11,806,370,346 rows, 92% of the pool, with
  no record of which files are missing; the load reads Hugging Face directly.
- `text` has a case-insensitive full-text index: `hasToken`, `hasAllTokens`, `hasAnyTokens`.

## Example queries

See [`queries/`](queries/).
