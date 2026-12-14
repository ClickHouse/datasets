# FineWeb — 25.9 billion English web pages from Common Crawl

The text of every page in Hugging Face's [FineWeb](https://huggingface.co/datasets/HuggingFaceFW/fineweb):
English pages from 110 Common Crawl snapshots (CC-MAIN-2013-20 to CC-MAIN-2025-26), extracted with
trafilatura, filtered for language and quality, and MinHash-deduplicated within each snapshot.

- Source: `HuggingFaceFW/fineweb` on Hugging Face, the `default` configuration — all 27,468 Parquet
  files of `data/<dump>/` at revision `9bb295ddab0e05d785b879661af7260fed5140fc`
- Coverage: 25,886,364,489 pages
- Updates: none scheduled; the revision is pinned
- License: [ODC-By 1.0](https://opendatacommons.org/licenses/by/1-0/); the pages also remain subject
  to [Common Crawl's terms of use](https://commoncrawl.org/terms-of-use)

## Tables

| Table | Rows | Description |
|---|---|---|
| `fineweb` | 25.9 B | one page: domain, URL, snapshot, fetch time, WARC id, text, token count |
| `fineweb_files` | 27,468 | the load ledger: one row per Parquet file, with its row count |

## Notes

- **The sort key is `(domain, url)`**, so everything about one website is one range of the table.
  `domain` is the URL's host without a leading `www.`. It is empty for 70 pages whose URLs have
  more than two slashes after the scheme (`https:////collectiony.com/`), as Common Crawl recorded them.
- **A page appears once per snapshot that kept it.** FineWeb deduplicated within each crawl, never
  across crawls, so `count()` over a domain counts fetches, not distinct URLs.
- **Not loaded:** the `sample-10BT`, `sample-100BT` and `sample-350BT` configurations, which are
  random subsets of the same rows.
- **Why not the copy on our Cloud service.** It was the first plan. Checked config by config against
  Hugging Face's counts on 2026-12-02, that copy holds 87 complete snapshots of 110; sixteen are
  partial and seven are missing, and it also holds half of `sample-350BT`, which repeats rows of
  the snapshots. So the load reads Hugging Face directly, file by file.
- `text` has a case-insensitive full-text index: `hasToken`, `hasAllTokens`, `hasAnyTokens`.

## Example queries

See [`queries/`](queries/).
