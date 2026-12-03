# Epstein files — the DOJ production and the House Oversight release, as text

203,034 pages of the United States Department of Justice's Jeffrey Epstein investigative files,
Bates-stamped and searchable; and, in a table of its own, the 25,800 files of the estate documents
the House Oversight Committee released on 12 November 2025.

- Source: [svetfm/epstein-fbi-files](https://huggingface.co/datasets/svetfm/epstein-fbi-files)
  on Hugging Face (CC BY 4.0) — an OCR of the DOJ production. Revision pinned.
- Coverage: 8,150 documents, 203,034 pages, 300 million characters
- Updates: none scheduled; the production is a fixed release and the OCR revision is pinned
- License: CC BY 4.0 for the OCR; the underlying documents are US government public records
- House Oversight: [teyler/epstein-files-20k](https://huggingface.co/datasets/teyler/epstein-files-20k),
  a verbatim re-upload of the withdrawn `tensonaut/EPSTEIN_FILES_20K`. **No licence is granted** —
  see [below](#the-house-oversight-release).

## Tables

| Table | Rows | Description |
|---|---|---|
| `epstein_files` | 203,034 | one page: Bates number, page number, OCR text, confidence |
| `epstein_files_house_oversight` | 25,800 | one file of the House Oversight release: Bates number, folder, text |
| `epstein_files_sources` | 2 | the load ledger, one row per source, with its pinned revision |

## Why this source and not a primary one

I went looking for an official bulk source first. None of them is loadable:

| Source | Problem |
|---|---|
| **FBI Vault** (`vault.fbi.gov/jeffrey-epstein`) | Durable `.gov` URLs and officially redacted — but it is the small 2019 FOIA release, 22 parts of 10–44 pages, and the PDFs have **no text layer at all**: `pypdf` extracts zero characters from all 44 pages of part 1. |
| **House Oversight 2025 releases** | The largest body of material, 60,000+ pages — but published through **Google Drive and Dropbox folders**, as scans. A loader pointed at a Drive folder is not a loader. |
| **justice.gov/epsteinfiles** | 404. |

So the OCR has to come from somewhere. Of the 30 Epstein datasets on Hugging Face, this one is
the most complete *and* the only substantial one with a clear permissive licence: 5.0 GB total,
CC BY 4.0, Bates numbers preserved, per-document confidence scores, and the source PDFs kept
alongside. The others are a 105 MB text blob with no licence stated, a 4.6 MB parquet of email
threads, and a 3.3 MB CSV extract.

Only the 316 MB `ocr/all_ocr.jsonl` is loaded. The repository's other 4.2 GB is someone's
embedding vectors — a model artefact that would date, not source material.

**The revision is pinned.** A Hugging Face dataset is a git repository and `main` moves; loading
`main` would mean the table silently changed meaning when the author re-ran their OCR.

## This is OCR, and both ways of counting it mislead

**By document** the corpus looks half unusable: of 8,150 documents, 2,307 produced no text at
all and score exactly 0, and the median document confidence is 0.54.

**By page** it is good: 193,610 of 203,034 pages (95%) come from documents scoring above 0.9,
only 1,517 pages are blank, and the page-weighted mean confidence is 0.977.

Both are true — the unreadable documents are overwhelmingly single pages, while the long ones
scanned cleanly. What survives from it is the rule:

> **Absence of a phrase from this table is not evidence the phrase is absent from the files.**

2,307 pages are unreadable, 1.14% of the corpus, and a text search can never reach them.
[`queries/04`](queries/04_what_the_unreadable_pages_are.sql) exists to be run before anyone
concludes something is not in the files.

`ocr_confidence` is **per document**, repeated on each of its pages. A high-confidence document
may still contain an illegible page. There is no per-page score to be had.

## The source's `page_count` is not a page count

It reads `1` for 7,935 of the 8,150 records regardless of the document's length —
`EFTA00005102` declares 1 and contains 100 pages of text. It is discarded. The `page_count`
column here is the number of pages actually found from the document's own `=== Page N ===`
markers, which is the only count that agrees with the text.

## On redaction

This is the official DOJ production, which the Department redacted before release. Nothing here
is unredacted and nothing has been reconstructed: where the page is blacked out, the OCR reads
blackout. No third-party "complete" or de-redacted compilation is used, and the victims' names
the Department withheld stay withheld.

## The House Oversight release

On 12 November 2025 the House Committee on Oversight and Government Reform released documents it had
subpoenaed from Epstein's estate — emails, correspondence, articles, manuscripts — stamped
`HOUSE_OVERSIGHT_010477` to `HOUSE_OVERSIGHT_033600`, as a Google Drive of images and text files.
That is the "Google Drive" problem in the table above, and someone solved it once: the text of all
25,800 files, the images through Tesseract OCR, published as `tensonaut/EPSTEIN_FILES_20K`.

- **It is a different production.** `epstein_files` is the DOJ's (EFTA stamps); the two share no
  Bates number — checked, and the monitor keeps checking.
- **2,867 documents are in it twice**: a text file from `TEXT/` and an image of the same page from
  `IMAGES/`. The text file is the cleaner one. `ORDER BY source = 'TEXT' DESC LIMIT 1 BY bates_number`
  keeps one per document; there are 22,933.
- **The original upload has been withdrawn** from Hugging Face. The table is loaded from a verbatim
  re-upload at a pinned revision, and that file is byte-for-byte the copy kept on our own Cloud
  service (the same 25,800 rows by `sum(cityHash64(filename, text))`, checked 2026-12-03).
- **No licence is granted.** The dataset card says so, and that the documents remain the copyright of
  their authors; they are published here as the public record of a congressional release, with the
  Committee's redactions and nothing more. A derivative on Hugging Face that labels the same text
  CC BY 4.0 was not used, because a label on a derivative cannot license the documents.

## Loading

```
epstein_files/populate/run.sh      # ~2 minutes
```

## See also

- [`enron`](../enron/) — the other document corpus here, and the other one where the obvious
  unique key turns out not to be one
