# CIA reading room — a million declassified documents, catalogued and OCR'd

A million declassified CIA documents: the catalogue, and the OCR of the documents themselves.

The CREST collection and the rest of the agency's FOIA reading room — intelligence reports,
cables, analyses, translations of Soviet journals, and twenty-five years of the in-house
journal *Studies in Intelligence*.

- Source: the [`ciareadingroom`](https://archive.org/details/ciareadingroom) collection on the
  Internet Archive, which is the only bulk route; the CIA's own site serves one page of
  search results at a time
- Coverage: **1,003,512 documents**, mostly 1940s to 1990s
- Updates: monthly
- License: **public domain**, as works of the US government

## Tables

| Table | Description |
|---|---|
| `cia_documents` | the catalogue: document number, title, date written, date released |
| `cia_document_text` | the OCR, joined on `doc_id` |

## Two phases, and the second one is slow

The catalogue comes from the Archive's bulk search API, which returns 10,000 items a request with
a cursor: about a hundred requests for the whole million. That is what `populate` does by
default and it takes a couple of minutes.

The text is one HTTP request **per document**, because that is how it is stored — a
`<doc_id>_djvu.txt` file inside each item. A million requests is the price and there is no
way round it, so it only runs when asked:

```
CIA_TEXT=1 lib/run.sh cia_readingroom populate
```

It is resumable — `cia_document_text` is its own ledger — and `CIA_TEXT_JOBS` is 6 because
the Internet Archive is a charity.

## The OCR is of carbon copies and rubber stamps

These are scans of mid-century typescript, much of it carbon copy, much of it stamped,
redacted or annotated by hand. The OCR is correspondingly rough, and whole pages come back
nearly empty where the original was blacked out. `chars` is in the table for that reason: it
is the quickest way to tell a document from a redacted cover sheet.

Titles are in capitals because that is how the cover sheets were typed.

## The dates are a Cold War curve

`doc_date` is present for 98% of the collection — only 19,977 of 1,003,512 rows carry the
`Date32` zero, `1900-01-01` — and what it shows is the shape of the thing: 277,704 documents
from the 1950s, 233,464 from the 1960s, then a long decline. After 1990 it nearly stops, at
21,456 for the whole decade, because declassification runs on a twenty-five-year clock and
the 1990s have only just started arriving.

`released_at` is the Internet Archive publication date, always present, and is a proxy for
the declassification release rather than the release itself.

## See also

- [`epstein_files`](../epstein_files/) — the other collection here of documents released
  under pressure rather than published
- [`textusenet`](../textusenet/) — the other million-document OCR-grade text corpus
