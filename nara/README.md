# United States National Archives catalogue — what is in the boxes, not the boxes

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
the document. `na_id` resolves at `https://catalog.archives.gov/id/<na_id>`, which is where
the images are.

More of it is digitised than you might expect: **19,080,476 of the 34,185,486 descriptions —
55.8% — have at least one scan**, and 503,390,397 scans in total. That is concentrated at
the bottom of the hierarchy, where it belongs: no record group, collection or series has a
scan of its own, because those are containers. Every digitised thing is a file unit or an
item.

## The hierarchy is flattened, not nested

American federal records are organised into **record groups** (18 is the Army Air Forces),
which hold **series**, which hold **file units**, which hold **items**. 554 record groups,
5,174 collections, 282,469 series, 26.9 million file units and 7.0 million items. The
largest single record group is 94, the Adjutant General's Office, at 6.1 million
descriptions. In the source each
description carries an `ancestors` array with the whole path; here the useful parts of it are
columns — `record_group`, `record_group_title`, `series_title`, `parent_na_id`, `depth` — so
a box can find its series and its record group without a recursive join.

## `na_id` is not quite a primary key

A description can belong to more than one collection, and the bucket publishes it under each,
so 2,769 of 34,185,486 rows share an `na_id` with another row — `1066640` is in both the
Truman confidential file and his president's secretary's file. `source_prefix` says which
copy you are looking at. Deduplicate with `LIMIT 1 BY na_id` if you are counting records
rather than catalogue entries.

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
