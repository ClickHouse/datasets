# FCC amateur radio licences — every US callsign, with the addresses truncated

The United States amateur radio licence database, from the FCC's weekly complete dump of the
Universal Licensing System. 1.7 million licences, active and dead, and 5.2 million recorded actions
against them going back to 1999.

- Source: <https://data.fcc.gov/download/pub/uls/complete/l_amat.zip> — 197 MB, regenerated Sundays
- Coverage: every amateur licence in ULS. Grants run from 1984; history from 1999
- Updates: weekly, Mondays
- License: US Government work, not copyrightable. The underlying record is public by statute.

## Tables

| Table | Rows | Description |
|---|---|---|
| `fcc_amateur_licenses` | 1,697,931 | one licence: callsign, class, status, dates, truncated geography |
| `fcc_amateur_history` | 5,168,198 | one action against a licence: issued, renewed, modified, expired |
| `fcc_amateur_files` | 1 per load | the ledger, one row per weekly snapshot |

## Names and street addresses are deliberately not here

The FCC's file carries, for all 1.7 million licensees, their **full name and home street address**.
It also carries the name of a club licence's trustee, and the name of whoever certified the
application. None of it is loaded.

All of it is public record by statute — it is what every callsign lookup site is built on, and the
FCC's own search will return it. But "lawfully public" and "republished in bulk with a SQL
interface over an anonymous endpoint" are different things, and this collection has answered the
same question once before: PeeringDB's table of named contacts is deliberately never loaded, and
that dataset's monitor asserts it does not exist.

What is kept is geography at a resolution that answers questions about *places* rather than about
*people*:

| kept | dropped |
|---|---|
| `city`, `state`, `zip3` (the first three digits) | `entity_name`, `first_name`, `mi`, `last_name`, `suffix` |
| `frn` — the FCC Registration Number, an opaque per-licensee id | `street_address`, `po_box`, `attention_line` |
| `trustee_callsign` — a callsign, not a name | `trustee_name`, the certifier's name |
| | `phone`, `fax`, `email` (the FCC already blanks these for amateur) |

A ZIP3 covers a region of a hundred thousand people or more. `frn` is what makes "all the licences
one holder has ever had" answerable without a name — see
[`queries/06_one_holder.sql`](queries/06_one_holder.sql).

That decision lives in a loader, and loaders get edited, so the monitor asserts it independently
against the live schema: **no column named for a name, a street or a contact detail may exist in any
`fcc_amateur*` table**, and `zip3` must never be longer than three characters. If a future change
to the projection reintroduces one, the check fails before anybody queries it.

If you need the full record, the FCC publishes it at the URL above. This is a deliberate narrowing,
not a claim that the wider data is secret.

## What is in it

```sql
-- The US amateur population over forty years, by class.
SELECT toYear(grant_date) AS year, operator_class, count()
FROM datasets.fcc_amateur_licenses
WHERE grant_date IS NOT NULL AND operator_class != ''
GROUP BY year, operator_class ORDER BY year;
```

From the 2026-10-11 snapshot: 822,954 active licences, 606,340 expired, 267,771 cancelled, 866
terminated. By class: 772,528 Technician, 375,648 General, 301,043 Amateur Extra, 96,177 Advanced,
63,488 Novice — the last two no longer issued, and still held.

`fcc_amateur_history` is the part that is actually a time series. A licence row says what is true
now; the history says what happened and when. Its most common codes, by volume: `LIREN` renewed,
`LIISS` issued, `SYSGRT` systematic grant, `LIAUA`, `LIEXP` expired, `LIMOD` modified, `LICAN`
cancelled, `LITIN` terminated, `VANGRT` vanity granted. A ten-year licence term means renewals
arrive in waves that echo the issuing waves a decade earlier, which is the clearest shape in the
table.

Join the two on `usi`, the FCC's own licence key — **not** on callsign. Callsigns are reissued, and
a history row belongs to the licence rather than to the string.

More in [`queries/`](queries/): the population by class and by state, the renewal wave, the upgrade
paths, and the vanity callsign programme.

## Quirks, kept as published

- `operator_class` is `P` on 52,313 licences, a code the FCC's own documentation does not define.
- A club or military-recreation licence has no operator class at all — it has a trustee.
- `radio_service` is `HA` for an ordinary licence and `HV` for a vanity one, which is why a 1970s
  callsign can carry a 2015 grant date.
- Dates are `MM/DD/YYYY` in the source. They are parsed by shape and then round-tripped, so a date
  that is not real becomes `NULL` rather than some other day — `parseDateTimeBestEffort` would
  return a `DateTime32`, and that saturates a bad year into 2106-02-07, a plausible-looking date in
  the future.

## Loading

There is no backfill: the FCC serves only the current week and keeps no archive of past snapshots,
so each run replaces both tables whole. The daily transaction files (`l_am_<dow>.zip`) exist and are
not used — a 197 MB weekly download is cheaper than the code to apply six days of diffs correctly
and then prove that it did.

```
fcc_amateur/populate/run.sh     # the current week
FCC_FORCE=1 fcc_amateur/populate/run.sh   # reload a snapshot already in the ledger
```

**The downloaded zip is not mirrored to the bucket's `raw/` prefix.** That prefix is served
publicly and anonymously, so mirroring would republish, unredacted, exactly what these tables take
care not to — and would build an archive of weekly snapshots of it that the FCC itself does not
keep. The loader deletes the file when it is done.

The file format is pipe-delimited with CRLF line endings, so the last field of every record carries
a trailing carriage return; the loader strips it. Field counts are fixed and uniform (HD 59, AM 18,
EN 30, HS 6, checked across all 10.5 million records), and the loader requires the exact count —
`splitByChar` on a record one field short would silently shift every column after the gap. The
layouts were derived from the data, not from the FCC's documentation, which still describes a
shorter HD record than the one it now publishes.
