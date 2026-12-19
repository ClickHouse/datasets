# LAION-Natural — CLIP embeddings of 514 million natural photographs from Re-LAION

The photographs of [Re-LAION-2B-en research-safe](../relaion_5b/) that a naturalness classifier scored above
0.7, each with its URL, the score, and a 768-dimension CLIP image embedding. Built by Roth & Hebart for
"How to sample the world for understanding the visual system" (CCN 2025). A large vector search dataset of
photographs; no vector index is built (brute force over 514 M vectors).

- Source: [`andropar/relaion2b-natural-embeddings`](https://huggingface.co/datasets/andropar/relaion2b-natural-embeddings)
  on Hugging Face, all 2,298 Parquet files at revision `bfc7465dcf1245bd605d35dcaf5d2177bbc2025a`
- Coverage: 514,367,913 photographs, crawled 2014-2021
- Updates: none
- License: the embeddings and scores [CC BY 4.0](LICENSE-cc-by-4.0.txt) (Roth & Hebart); the URLs come from
  Re-LAION, [Apache 2.0](LICENSE-apache-2.0.txt). The images belong to the sites that host them.

## Tables

| Table | Rows | Description |
|---|---|---|
| `laion_natural` | 514 M | domain, url, natural score, row in LAION-2B-en's embeddings, `embedding` Array(Float32) of 768 |
| `laion_natural_files` | 2,298 | the load ledger: one row per Parquet file, with its row count |

## Notes

- **Every photograph is one of [`relaion_5b`](../relaion_5b/)'s en subset**, so it comes from the cleaned
  release: the links to suspected child sexual abuse material and most NSFW images were removed
  before the classifier ran. Both tables sort by `(domain, url)`, computed the same way, so a join on
  those two columns with `subset = 'en'` brings in captions, sizes and the rest.
- **Which CLIP model.** The source's card names CLIP ViT-H/14, whose image embeddings have 1,024
  dimensions; these have 768, the dimension of ViT-L/14, which is the model of LAION-5B's own
  embeddings. Every value is a float16 widened to float32, as in LAION's embedding files, and
  `feature_row_id` is documented as the row in LAION-2B-en's original embeddings. Compare these
  vectors only with each other, or with ones you have checked come from the same model.
- **The vectors are unit length**, so `dotProduct` ranks the same as cosine similarity and is cheaper.
- **About 0.004% of rows repeat exactly** (the same URL and `feature_row_id`; 9 pairs in a file of
  223,906). The source has them and so does the table.
- **"Natural" is a learned score**: photographs of the natural and everyday world, as opposed to
  graphics, text, products on white and the like. See
  [`andropar/relaion2b-natural`](https://huggingface.co/datasets/andropar/relaion2b-natural) for the
  classifier and the scores of all 2.1 billion images.
- **Image URLs are third-party links**; many have gone offline since 2021.
- **The authors intend it for research use**, and LAION's recommendation for Re-LAION applies to the
  URLs: research, not industrial settings or end products in their original form.

## Example queries

See [`queries/`](queries/).
