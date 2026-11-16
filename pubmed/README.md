# PubMed — every citation in the biomedical literature, with its MeSH headings and references

The whole of PubMed: 40-odd million citations from 1781 to this week, each with its title,
abstract, authors and their affiliations, journal, the MeSH headings a human indexer assigned
it, the substances it names, the grants that paid for it — and, for modern records, the
reference list the publisher deposited, which makes a citation graph of some 1.1 billion edges.

This is PubMed rather than MEDLINE. MEDLINE is the indexed core, the records that carry MeSH;
PubMed is that plus ahead-of-print citations, publisher-supplied records that were never
indexed, and the out-of-scope articles of indexed journals. `status` says which a row is.
Everything NCBI distributes is here, not just the indexed subset.

- Source: https://ftp.ncbi.nlm.nih.gov/pubmed/ — the annual `baseline/` (1,334 files for 2026,
  30,000 citations each, ~25 GB gzipped) and the daily `updatefiles/`, which carry new
  citations, revisions of old ones and withdrawals
- Rows: **~40 M citations**, **~1.1 B references**
- Updates: daily. The two directories share one numbering, so a file is loaded exactly once
  whichever it came from
- License: NLM's
  [terms and conditions](https://www.nlm.nih.gov/databases/download/terms_and_conditions.html)
  permit redistribution. They ask three things of anyone who does, and this is the first:
  the data is **courtesy of the U.S. National Library of Medicine**, which does not endorse
  this republication. The third is why the updater runs daily — NLM asks redistributors to
  "maintain the most current version of all distributed data, or make known in a clear and
  conspicuous manner" that it is not current. Note also that NLM does not warrant the
  copyright status of what is inside a record: some abstracts carry the publisher's own
  copyright even though the citation that holds them is free to pass on

## Tables

| Table | Rows | Description |
|---|---|---|
| `pubmed` | ~40 M | One row per PMID: the citation, its MeSH headings, authors, chemicals and grants |
| `pubmed_references` | ~1.1 B | The citation graph — one row per reference, with the cited PMID where the publisher gave one |
| `pubmed_files` | ~1,700 | The load ledger, one row per XML file taken from NCBI |

## A revision is a new row, and the newest wins

`pubmed` is a `ReplacingMergeTree` versioned by `date_revised`. NCBI reissues a citation
whenever anything about it changes — a correction, a MeSH heading assigned months after
publication, a retraction notice — and the daily files carry the whole record again rather than
a diff. So the same PMID arrives many times over a year and the engine keeps the newest.

**Use `FINAL`**, or `GROUP BY pmid` with `argMax(..., date_revised)`, unless you genuinely want
every revision. A plain `count()` answers "how many versions have I got", which is not the same
question as "how many papers", and the gap between them grows all year.

A withdrawn citation is a row, not an absence: `deleted = 1`, stamped with the date of the
update file that withdrew it, so that it supersedes the live version and a reader can tell a
PMID that was taken back from one that never existed.

## The dates are coerced, and the original is kept

A journal issue is not always dated with a date. PubMed records `1975 Jun`, `Winter 1998` and
`1975-1976` as written, in a `MedlineDate` element. `pub_date` is the best `Date32` that can be
made of such a thing — the first day of the earliest month it names — and `pub_date_raw` is what
the record actually said. Where a record gives no usable year at all, `pub_date` is the epoch;
filter it out rather than believing it.

## What the reference list is and is not

36.9 references on a sample of 3,000 modern citations, and 92% of those name the PMID of the
work they cite — so this is a graph between PubMed ids, not just a pile of strings. But it only
exists where a publisher deposited it. Coverage is a publisher-by-publisher matter and thins
out going backwards, so a reference count of zero means "not deposited" far more often than it
means "cites nothing", and any citation count taken from it is a lower bound.

How far it thins is easiest to see one baseline file at a time, since the baseline is cut in
PMID order. `pubmed26n0611.xml.gz` holds 30,000 citations and 1,497 references; its neighbours
either side hold about 230,000 each. It is not a parse failure — the file is 5.8 MB against
their 45 MB, 95,936 of its date elements say 1948, and 73 of its 30,000 records carry an
abstract at all. That block is OLDMEDLINE: papers from 1947-48 whose bibliographic stubs were
retrofitted into PubMed decades later, with no abstract and no reference list to deposit. They
sit in the middle of the numbering rather than at the start, because a PMID records when NLM
entered a citation, not when the paper was published — which is also why `pmid` is no proxy for
age and `pub_date` is the column to sort by.

## Example queries

See [`queries/`](queries/).
