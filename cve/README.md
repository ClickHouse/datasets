# cve — every CVE ever issued, and whether anyone is actually using it

413,350 vulnerability records from the CVE Program's own catalogue — the upstream source that
NVD and everyone else build on — joined to CISA's list of the ones seen exploited in the wild and
to the full daily history of EPSS exploit-probability scores.

- CVE records: [CVEProject/cvelistV5](https://github.com/CVEProject/cvelistV5), free to use per
  the [CVE Program Terms of Use](https://www.cve.org/Legal/TermsOfUse)
- Known exploited: [CISA KEV](https://www.cisa.gov/known-exploited-vulnerabilities-catalog),
  public domain
- Exploit probability: [EPSS](https://www.first.org/epss/) from FIRST.org, CC BY 4.0
- All three and their terms: [`LICENSE-cve.txt`](LICENSE-cve.txt)
- Updates: hourly (the CVE Program publishes a delta about every hour)

## Tables

| Table | Rows | Description |
|---|---|---|
| `cve` | 413,350 | one per identifier: metadata, description, CWE, the chosen CVSS, SSVC, and the raw record |
| `cve_affected` | 1.35 M | one per version claim — what each CVE says is vulnerable |
| `cve_references` | 2.25 M | every advisory, patch and writeup a record points at |
| `cve_metrics` | 293 k | every severity score from every scorer, not just the chosen one |
| `cve_kev` | 1,756 | the ones CISA has seen exploited |
| `cve_epss` | ~360 M | every CVE's exploit probability, every day since 2021-04-14 |

## A CVE is a name, not a risk assessment

The record says who assigned the identifier, when, what they claimed, and what they listed as
affected. It does not say whether anyone was ever attacked. That is what the other two sources
are for, and the three together are the point of this dataset:

```sql
SELECT coalesce(nullIf(c.cvss_severity, ''), 'UNSCORED') AS severity,
       count() AS cves, countIf(k.cve_id != '') AS exploited,
       round(100 * countIf(k.cve_id != '') / count(), 3) AS pct
FROM datasets.cve AS c LEFT JOIN datasets.cve_kev AS k USING (cve_id)
WHERE c.state = 'PUBLISHED' GROUP BY severity ORDER BY pct DESC
```

| severity | CVEs | exploited | % |
|---|---|---|---|
| CRITICAL | 23,589 | 620 | 2.63 |
| HIGH | 87,592 | **922** | 1.05 |
| MEDIUM | 102,887 | 208 | 0.20 |
| LOW | 9,637 | 9 | 0.09 |
| UNSCORED | 173,256 | 0 | 0 |

Severity does predict exploitation — a CRITICAL is 28× more likely to be exploited than a LOW.
But **more HIGHs are exploited in absolute terms than CRITICALs**, because there are four times
as many of them. Patching by severity band alone spends most of its effort on the 97% of
CRITICALs nobody ever attacks.

**18,630 records are `REJECTED`** — withdrawn identifiers, kept forever so references to them
still resolve. Almost every analysis wants `state = 'PUBLISHED'`; forgetting it runs ~4.5% high.

## The EPSS history is the interesting part

A single day of EPSS is available from FIRST directly. What a table of **every day since
2021-04-14** gives you is the shape — how fast the model reacted to a disclosure, which CVEs it
was early on, and whether it saw exploitation coming at all:

```sql
-- What the model thought of Log4Shell, day by day, as the world found out.
SELECT score_date, epss, percentile, bar(epss, 0, 1, 50)
FROM datasets.cve_epss WHERE cve_id = 'CVE-2021-44228' ORDER BY score_date
```

| date | epss | percentile |
|---|---|---|
| 2021-12-11 | 0.159 | 0.973 |
| 2021-12-13 | 0.188 | 0.978 |
| 2021-12-14 | **0.503** | 0.997 |
| 2021-12-17 | **0.918** | 0.9997 |

Six days from "notable" to "near-certain". It has sat at 0.99999 ever since.

`queries/05` asks the harder version: for each CVE that CISA later added to KEV, what did EPSS
say the **day before** it was added? The answer is that the model mostly saw it coming — **612 of
them were already in the top decile**, averaging 0.537, against 83 in the 40th–50th.

**Three file formats and nine holes.** EPSS v1 files (2021) carry only `cve,epss` — no
percentile column and no model marker — so `percentile` is 0 for those days and `model_version`
empty; assuming today's shape failed 289 of the 1,654 days on the first run. And nine days were
never published at all (2021-04-22…26, 2021-06-07, 2021-06-18, 2022-07-14, 2024-12-01), so a gap
there is the source's, not the loader's.

**Scores are not comparable across model versions.** EPSS has been retrained several times and
each retraining moves every score at once — a step in a series is usually the model changing its
mind, not the world. `model_version` is on every row, and `percentile` (rank within that day) is
the measure that survives retraining.

## The CVSS columns are one score chosen out of several

A record can carry CVSS v2, v3.0, v3.1 and v4.0 at once, and CISA's Vulnrichment programme adds
more in a separate container. The `cvss_*` columns on `cve` are **the newest version available,
preferring the CNA's own score over an enricher's at the same version**, with `cvss_source`
naming the container. Every score, including the ones not chosen, is in `cve_metrics`.

**They are not comparable across versions.** v4.0 is not v3.1 recalibrated: `CVE-2026-47116`
carries 9.2 under v4.0 and 9.8 under v3.1 from the same CNA for the same bug. Group by
`cvss_version` before comparing anything.

## Reading `cve_affected` correctly

**`default_status` inverts the meaning of the list.** Where it is `affected`, the versions listed
are the exceptions that are *safe*; where it is `unaffected`, the listed versions are the
vulnerable ones. Reading the rows without it gets the answer backwards for about a quarter of the
records that set it.

**The version fields are prose as often as they are versions** — `2026.2.3 and all previous
versions` is a real and common value. There is no comparison that works across all of them, so
they are kept verbatim rather than parsed into something that would be wrong a third of the time.
`version_type` (`semver`, `custom`, `git`, …) is the CNA's own hint.

## The whole record is kept

`cve.record` is the JSON exactly as filed, about 10 KB a row. The format carries far more than
any flattening can — credits, timelines, workarounds, solutions, per-provider extensions — and
this keeps all of it reachable without going back to the source.

```sql
SELECT JSONExtractString(record, 'containers', 'cna', 'solutions', 1, 'value')
FROM datasets.cve WHERE cve_id = 'CVE-2026-28329'
```

## Loading

```
cve/populate/run.sh      # the full catalogue, KEV, and all of EPSS history (~40 minutes)
cve/update/run.sh        # hourly: the delta, KEV again, the day's EPSS
```

The CVE Program publishes the whole catalogue as a GitHub release about every hour: a 641 MB
`all_CVEs_at_midnight.zip.zip` (**double-zipped** — the outer archive contains `cves.zip`, which
contains the tree) and a ~4 MB hourly delta. Unpacked it is 413,350 files and 4.1 GiB, and
ClickHouse reads the whole tree through one glob in ten seconds, so nothing is converted or
concatenated first.

**The delta is whole records, not diffs**, so applying it is an ordinary insert and the
`ReplacingMergeTree` collapses the older copy on merge. The child tables' sort keys therefore
have to *identify* a row rather than merely locate it.

**One cost: the child tables cannot shrink on a delta.** If a CNA removes a product from a record
— or rejects it outright, as happened to `CVE-2026-115516` the day after it was published — the
main row is replaced but the old `cve_affected` rows have nothing to replace them, and survive
until the next full `populate`. The monitor counts them so the drift is visible rather than
assumed away.

## See also

- [`github_events`](../github_events/) — the commits and pull requests that fix these
- [`openalex`](../openalex/) — the research literature, where the techniques come from first
