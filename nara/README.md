# United States National Archives catalogue

What is in the boxes. Every archival description NARA publishes — from a whole record group
down to a single photograph — with the agency that created it, where it sits in the
hierarchy, the dates it covers, whether anyone may see it, and whether it has been digitised.

- Source: [`s3://nara-national-archives-catalog`](https://registry.opendata.aws/nara-national-archives-catalog/)
  — public, listable, 366,961 objects and 949 GB of JSON
- Coverage: the whole catalogue, from colonial records to last year
- Updates: monthly — new record groups are picked up as NARA publishes them
- License: **public domain**, as works of the US government

## Tables

| Table | Description |
|---|---|
| `nara_descriptions` | one archival description |
| `nara_prefixes` | the loader's ledger, one row a record group or collection |

## This is a finding aid, not the records

A row tells you that something exists, what it is, and where it is held. It does not contain
the document. `digital_objects` counts the scans NARA has made — 0 for the great majority —
and `na_id` resolves at `https://catalog.archives.gov/id/<na_id>`, which is where the images
are if there are any.

## The hierarchy is flattened, not nested

American federal records are organised into **record groups** (18 is the Army Air Forces),
which hold **series**, which hold **file units**, which hold **items**. In the source each
description carries an `ancestors` array with the whole path; here the useful parts of it are
columns — `record_group`, `record_group_title`, `series_title`, `parent_na_id`, `depth` — so
a box can find its series and its record group without a recursive join.

## 1900-01-01 means "no date", not 1900

`start_date`, `end_date` and the two coverage dates are `Date32`, and the zero value shows as
`1900-01-01`. NARA leaves dates blank far more often than not, especially below series level.
Filter with `start_date > '1900-01-01'` before drawing anything with a time axis.

## Nothing is downloaded

The bucket is public, so the server reads the JSONL straight out of S3 with `NOSIGN` and the
flattening happens on the way in — 949 GB of nested JSON never touches local disk and becomes
a few tens of GB of columns. The unit of work is one record group or collection prefix, which
is the granularity the bucket is organised at.

## See also

- [`courtlistener`](../courtlistener/) and [`govinfo`](../govinfo/) — the records of the other
  two branches, and unlike this one they contain the documents
