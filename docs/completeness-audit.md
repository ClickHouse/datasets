# Is every dataset the whole dataset?

The rule, set 2026-11-07: **load what the source publishes, all of it.** A partial dataset is
worse than an absent one, because every count taken from it is wrong in a way that does not
announce itself — nothing in `SELECT count() FROM edgar_logs` said it was 2.4% of the record.

Narrowing belongs behind an environment variable for smoke tests, never in a default. Size
and politeness are reasons to make a load slow, resumable and background; they are not
reasons to make it partial.

This is the audit that followed, measured 2026-11-07.

## Fixed

| Dataset | Was | Now |
|---|---|---|
| `edgar_logs` | 91 days of 2017 — the populate defaulted to "the last complete quarter" | **done 2026-11-08**: the whole archive, 2003-02-14 to 2017-06-30, 5,251 days and 26,520,213,281 requests. The SEC published nothing after 30 June 2017, so that is the end of the record rather than the end of the load. |
| `goes_glm` | `GLM_FROM` defaulted to 2024-01-01 | 2018-02-13, which is day 044 of 2018 and the first GLM granule NOAA published |

## Still partial

**`crossref`** — 43,401,805 works against a corpus of roughly 165 million. The populate has
two paths: the complete public data file (`CROSSREF_DATA_FILE`, every shard) and a REST API
fallback that fetches a date range, defaulting to works published in 2024. What is loaded
came from the fallback. The fix is the data file, not a wider date range, and it is a
separate job rather than a one-line default change.

**`chronicling_america`** — 1,236 of the archive's 3,064 batches, 9.5 million pages of
roughly 20 million. Not a design decision: 19 hours and 1.1 TB in, the whole of
`chroniclingamerica.loc.gov/data/` began answering `HTTP 429` with `cf-mitigated: challenge`,
which is Cloudflare bot protection rather than a rate limit — no `Retry-After` to honour and
no number of retries that gets through. The host's other paths now 308 to `www.loc.gov`;
`/data/` is still the live bulk route, so this is a block to wait out, not a move to follow.

The loader made it worse by not noticing. Every remaining batch spent its five retries and
failed, and the run walked the rest of the queue the same way: 1,325 refused requests, and a
transient block that would have ended as a cheerful "done" with 60% of the archive missing.
Fixed on 2026-11-07 — the first 429 raises a marker, every other worker exits without a
request, and the parent turns it into a failed run with the count it reached.

**`govinfo`** — four of the fifteen bulk collections, up from one on 2026-11-07. BILLSTATUS
is the metadata of every bill since 2003; added beside it are `BILLS` (the full text of every
version of every measure from the 113th Congress, 136,300 documents), `FR` (every Federal
Register document since 2000, 807,421 of them) and `STATUTE` + `PLAW` (every law Congress
has enacted since 1789, 108,428 including the treaties and proclamations the volumes carry).

Eleven remain, and they are a smaller prize than the first four. `CFR` is 31 annual snapshots
of the whole body of federal regulation and `ECFR` is the current one — the state rather than
the change, where `govinfo_fr_documents.cfr_refs` already records which parts each rulemaking
amended. `COMPS` is 2,723 compiled statutes. `BILLSUM` duplicates what BILLSTATUS already
provides. The remaining six are small: the Government Manual, the House rules manual,
Commerce Business Daily to 2001, the Public Papers of the Presidents to 2016, the Supreme
Court decisions of 1937, and the Privacy Act issuances.

Bill text before 2013 cannot be had in bulk: the BILLS collection starts at the 113th
Congress and the older documents are on govinfo's search API one at a time, which is the
objection that rules out NASA NTRS and UK Discovery.

**`hansard`** — 18,097 sitting days of the 40,838 the nine series offer. Commons is complete
(16,066 days, 1919-02-04 to 2026-11-04); the Lords is part-loaded and Westminster Hall,
Holyrood, Stormont and the four written-answer and written-statement series have not started.
This one is simply still running, and at the ~2,000 days an hour it reached it needs about
eleven more. The same burn-the-queue flaw was fixed here too, with a threshold rather than a
single failure: mySociety 503s one request at a time under load, so the run gives up after 50
consecutive failures and not before.

## Defined but never loaded

These have table definitions and a populate and no rows. Each needs a run, not a fix:

`ais`, `adsb`, `energy_charts`, `caida`, and the rest of the list in the
`defined-is-not-loaded` note — check with

```sql
SELECT name FROM system.tables
WHERE database = 'datasets' AND engine LIKE '%MergeTree%' AND coalesce(total_rows, 0) = 0
ORDER BY name
```

## Deliberately partial, and documented as such

Dropping a column or a sub-collection is a different decision from loading some of the rows,
and each of these says so in its own README:

- `chronicling_america` — the ALTO XML is not loaded. It is 97% of the download and is word
  coordinates for page images the archive does not publish.
- `courtlistener` — `html_with_citations` is not loaded. It duplicates whichever of the seven
  text columns is set.
- `cia_readingroom` — the OCR is behind `CIA_TEXT=1`, because it is a million separate HTTP
  requests. The catalogue is complete.
- `nara` — the catalogue, not the scans. The scans are not in the bucket.
- `peeringdb` — the `poc` table is deliberately never loaded: it is personal contact details.
- `fcc_amateur` — no names and no street addresses.

## Cannot be loaded, and why

See `docs/government-archive-candidates.md` for the full reasoning on NASA NTRS, UK National
Archives Discovery, DTIC, EUR-Lex and USAspending. The short version is that a source with no
bulk route, where the only option is tens of thousands of requests to a public search API, is
one this collection leaves alone.
