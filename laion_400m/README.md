# LAION-400M, cleaned — 361 million image-text pairs with CLIP embeddings of both

Image URLs from Common Crawl with their alt-text captions, the CLIP ViT-B/32 embeddings (512 dimensions)
of both the image and the caption, the image-caption similarity and an NSFW label. The rows are those of
LAION's 2024 cleaned release, [Re-LAION](https://laion.ai/blog/relaion-5b/): LAION-400M without the links to suspected child sexual
abuse material that it contained. A large dataset for vector search benchmarks and multimodal retrieval;
no vector index is built (brute force over 361 M vectors).

- Source: [`laion/relaion400m`](https://huggingface.co/datasets/laion/relaion400m) on Hugging Face (gated;
  revision `2bf7009eb1967520f9cc5127d858cd3e39427b3e`) for which rows exist, and the original release at
  `deploy.laion.ai` for the embeddings, matched row by row
- Coverage: 361,020,613 image-text pairs, crawled 2014-2021
- Updates: none
- License: [Apache 2.0](LICENSE-apache-2.0.txt) (Re-LAION); the embeddings come from LAION-400M, released
  under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The images belong to the sites that host them.

## Tables

| Table | Rows | Description |
|---|---|---|
| `laion_400m` | 361 M | url, caption, NSFW, similarity, licence, shard and key, image size, `image_embedding` and `text_embedding` Array(Float32) of 512 |
| `laion_400m_files` | 410 | the load ledger: one row per original file, with its rows and how many of them were kept |

## Notes

- **Why it is cleaned.** In December 2023 the Stanford Internet Observatory found links to suspected
  child sexual abuse material in LAION-5B, and LAION withdrew both LAION-5B and LAION-400M. In 2024 it
  published cleaned versions, matched against lists from the Internet Watch Foundation and the
  Canadian Centre for Child Protection. This table has exactly the rows of the cleaned LAION-400M.
  The original release is still online, so the cleaning had to be enforced here: an original row the
  cleaned release lacks is never written, not even temporarily.
- **How the embeddings were matched.** The cleaned release has no embeddings, and the original
  release keeps them in `.npy` files that line up with its metadata by position. Each cleaned row is
  found in the original by `(url, caption, key)`, and the embeddings at that position come with it.
  The load ends by checking that the table has the same count as the cleaned release and the same
  rows, compared by a checksum over every column but the embeddings.
- **`id` is the row's position in the original release**: file × 10,000,000 + row. The cleaning
  removed about 12% of the rows, so ids have gaps.
- **177,082 rows appear twice**, with the same URL, caption, key and everything else: the same image
  in two download shards. They were duplicated in the original and are duplicated in the cleaned release.
- **NULLs are the source's:** 15,443 rows have no caption; about 442,000 have no NSFW label, 539,000
  no similarity and 404,000 no licence.
- **Image URLs are third-party links**; many have gone offline since 2021.
- **LAION's usage recommendation.** LAION releases these datasets for research and advises against
  using them in industrial settings or for end products in their original form. It also warns that
  they can contain links to explicit and disturbing images: CLIP's NSFW label is a filter, not a
  guarantee, and the cleaning removed known abuse material, not adult content.

## Example queries

See [`queries/`](queries/).
