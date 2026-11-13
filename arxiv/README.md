# arXiv — every paper since 1991, with abstracts and the authors' own source

Every paper on arXiv since 1991: metadata and abstracts, and the authors' own source for the full
contents.

- Source: OAI-PMH at <https://export.arxiv.org/oai2>, and the `arxiv` S3 bucket in `us-east-1`
- Coverage: 1991-08 to today, ~2.8 million papers
- Updates: daily, incrementally by datestamp
- License: arXiv's metadata is CC0; each paper's source carries whatever licence its authors
  chose, which is in the `license` column and is often "no licence stated"

## Tables

| Table | Description |
|---|---|
| `arxiv_papers` | one paper: title, abstract, authors, categories, revision history, DOI, journal ref |
| `arxiv_text` | the submitted source — LaTeX, not extracted prose |
| `arxiv_tarballs` | the load ledger for the S3 source tarballs |

## The two halves have very different terms

**Metadata and abstracts are free.** OAI-PMH is the route arXiv asks bulk users to take, and it
serves the complete corpus at ~1,300 records a page. No account, no key.

**The full contents are not.** They live in a **requester-pays** S3 bucket in `us-east-1`:
**6.6 TiB in 13,711 tarballs** under `src/` as of November 2026, measured, plus a larger `pdf/`
prefix that this dataset does not read. Every byte is billed to whoever downloads it, and
arXiv states plainly that the corpus must not be crawled off the website, so there is no free
alternative and none should be improvised.

**What it actually costs depends entirely on where you run it.** Out to the internet, 6.6 TiB
at $0.09/GB is about **$600**. From an EC2 instance *in us-east-1* — which is where this
collection's writer runs — S3 transfer within the region is free and the bill is the GET
requests alone, which for 13,711 objects is cents. If you are going to load this, do it from
us-east-1.

The loader therefore does the metadata unconditionally and the full contents only when AWS
credentials are present. Without them it loads the metadata, says so, and stops.

### What to set

In `config.env` (git-ignored, machine-local):

```sh
AWS_ACCESS_KEY_ID=AKIA...
AWS_SECRET_ACCESS_KEY=...
ARXIV_S3_REGION=us-east-1          # optional; the bucket is in N. Virginia
ARXIV_S3_JOBS=4                    # optional; tarballs in flight, kept small on purpose
```

The credentials need nothing but the ability to pay: `s3:GetObject` on `arn:aws:s3:::arxiv/*`
plus `s3:ListBucket`.

ClickHouse reads requester-pays buckets directly — the header is a table-function argument:

```sql
SELECT count() FROM s3(url, key, secret, headers('x-amz-request-payer' = 'requester'))
```

The loader does not write it that way, because a secret in a query lands in `system.query_log`.
It renders an endpoint-scoped server config instead, carrying the credentials *and*
`header: 'x-amz-request-payer: requester'`, so the call site names neither. That is how the
manifest is read.

The tarballs themselves still go through the AWS CLI, for an unrelated reason: each member is a
`.gz` that is *either* a TeX file or a tar of the whole submission, and telling them apart needs
the decompressed bytes sniffed. That is two levels of nesting with a format decision in the
middle, which no table function expresses, so the extractor needs the bytes on disk whoever
fetches them. They are deleted immediately after — at ~500 MB each and billed once,
re-downloading costs real money, which is what `arxiv_tarballs` exists to prevent.

## `arxiv_text` is source, not prose

arXiv distributes what authors uploaded. For the large majority that is a TeX document and its
bibliography; converting it to plain text means picking a renderer and losing the mathematics,
the structure and the citations. The source is stored instead and the choice left to the reader.

What is in a submission is not predictable from its name, so the loader sniffs it: a gzipped
single file, or a gzipped tar of the whole project. `format` records what arrived — `latex`,
`pdf-only` for the minority who supplied only a PDF, `withdrawn` for withdrawal stubs. Figures
are listed in `files` but not stored: they are most of the bytes and none of the contents.

## One row per paper, not per version

A v7 is the same paper as its v1. Collapsing them would turn "how many papers are there" into a
question about submissions, so `arxiv_papers` has one row per paper and the revision history
lives in `versions`. `created` is v1's date and `updated` the latest.

Both id schemes are permanent and both appear: the pre-2007 `hep-th/9901001` with an archive
prefix, and the modern `2301.12345`. They are kept exactly as arXiv writes them.

`authors` is a single string, comma separated, in submission order — deliberately not an array.
Names contain commas, collaborations are a single author, and every splitting rule gets some of
it wrong.

## Loading

```
lib/run.sh arxiv populate --local          # metadata; full contents too if AWS creds are set
ARXIV_SKIP_TEXT=1 lib/run.sh arxiv populate --local   # metadata only
```

The harvest checkpoints its OAI resumption token after every page, so an interrupted run resumes
where it stopped. arXiv answers 503 with a `Retry-After` when it wants you to slow down; that is
part of the protocol and the harvester waits exactly as asked rather than backing off blindly.
