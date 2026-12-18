# Re-LAION-5B — 5.3 billion image URLs and captions, LAION-5B with the unsafe links removed

Image URLs from Common Crawl with their alt-text captions, CLIP image-caption similarity, LAION's NSFW and
watermark scores, the detected language and the outcome of LAION's own download of each image (size,
EXIF, md5). This is [Re-LAION-5B research-safe](https://laion.ai/blog/relaion-5b/), LAION's 2024 release of LAION-5B: the links to
suspected child sexual abuse material are removed, and so are most NSFW images.

- Source: three gated Hugging Face repositories, loaded in full at pinned revisions, one `subset` each:
  [`laion/relaion2B-en-research-safe`](https://huggingface.co/datasets/laion/relaion2B-en-research-safe) (`en`, revision `dbf87208`),
  [`laion/relaion2B-multi-research-safe`](https://huggingface.co/datasets/laion/relaion2B-multi-research-safe) (`multi`, `6f07ad44`) and
  [`laion/relaion1b-nolang-research-safe`](https://huggingface.co/datasets/laion/relaion1b-nolang-research-safe) (`nolang`, `e92d45a2`)
- Coverage: 5,346,926,774 image-text pairs (en 2,097,693,557, multi 2,057,910,491, nolang 1,191,322,726), crawled 2014-2021
- Updates: none
- License: [Apache 2.0](LICENSE-apache-2.0.txt). The images belong to the sites that host them.

## Tables

| Table | Rows | Description |
|---|---|---|
| `relaion_5b` | 5.35 B | domain, url, caption, subset, language, CLIP similarity, punsafe, pwatermark, LAION's hash and key, download status, image size, EXIF, md5 |
| `relaion_5b_files` | 384 | the load ledger: one row per Parquet file, with its row count |

## Notes

- **What was removed, and why.** In December 2023 the Stanford Internet Observatory found links to
  suspected child sexual abuse material in LAION-5B, and LAION withdrew it. Re-LAION-5B removes 2,236
  links matched against lists from the Internet Watch Foundation and the Canadian Centre for Child
  Protection, plus samples caught by keyword filters from child-protection organisations. The
  *research-safe* variant loaded here also removes images LAION's detector scores as NSFW
  (`punsafe > 0.45`). The *research* variant, which keeps them, is not loaded.
- **No embeddings.** Re-LAION-5B is links and metadata only. For CLIP embeddings over image-text pairs,
  see [`laion_400m`](../laion_400m/) and [`datacomp`](../datacomp/).
- **The sort key is `(domain, url)`**, so one website's images are one range of the table. Captions
  have a full-text index: `hasToken(caption, 'lighthouse')`, `hasAllTokens(caption, 'red bicycle')`.
- **`language`** is `'en'` for the en subset, the detected language for multi, and `''` for nolang,
  whose captions had no detectable language.
- **About 4.6% of the images failed LAION's own download** (`status` is `'failed_to_download'` or
  `'failed_to_resize'`, with the reason in `error_message`). For those, the size, EXIF and md5 columns
  are NULL.
- **`key` is LAION's sample id**, ten digits zero-padded in the source; `leftPad(toString(key), 10, '0')`
  gives it back. `hash` is LAION's hash of the sample, unique within each subset.
- **Image URLs are third-party links**; many have gone offline since 2021.
- **LAION's usage recommendation.** LAION releases Re-LAION for research, "especially for conducting
  basic research on various open multi-modal foundation models", and advises strongly against using it
  in industrial settings or for end products in its original form. It also warns that the data can
  link to explicit and disturbing images: the NSFW filter removes most of them, not all.

## Example queries

See [`queries/`](queries/).
