# RPKI — which AS may originate which prefix, cryptographically, daily since 2015

Every Route Origin Authorisation in the global RPKI, every day since March 2015: which AS is
cryptographically authorised to originate which prefix, as the repository actually resolved that
day.

- Source: <https://ftp.ripe.net/rpki/> — RIPE NCC's daily validator archive
- Coverage: 2015-03 to today, eleven trust anchors, ~1.2 billion rows
- Updates: daily
- License: public archive, no registration. The underlying objects are published by the RIRs.

## Tables

| Table | Description |
|---|---|
| `rpki_roas` | one ROA, as resolved on one day under one trust anchor |
| `rpki_files` | the load ledger, one row per TAL-month, naming the days loaded |

## Why the daily history is the point

A ROA is a signed statement: *AS X may announce prefix P, at lengths up to M*. It is what turns a
BGP announcement from a claim into a checkable claim. Validity is therefore a function of time —
an announcement that is RPKI-valid today may have been invalid, or simply unsigned, on the day it
was made, and a hijack is only interesting against the ROAs that existed while it was happening.
A current ROA table cannot answer that; eleven years of daily ones can.

```sql
-- When did this prefix become signed, and by whom?
SELECT min(snapshot_date) AS first_seen, max(snapshot_date) AS last_seen, asn, max_length, tal
FROM datasets.rpki_roas
WHERE prefix_ip = toIPv6('::ffff:8.8.8.0') AND prefix_length = 24
GROUP BY asn, max_length, tal ORDER BY first_seen;
```

## `max_length` is the trap

A ROA for `10.0.0.0/16` with `max_length` 24 authorises every more-specific announcement down to
/24. The *same* ROA with `max_length` 16 authorises only the /16 exactly — and makes every more
specific announcement of that space **invalid** rather than merely unsigned, which is the whole
mechanism behind RPKI's protection against more-specific hijacks. Any query that compares an
announcement to a ROA without taking `max_length` into account will call valid announcements
invalid.

## Two more things that surprise people

**A prefix can be covered by several ROAs at once**, from different ASes, with different max
lengths, under different trust anchors. Counting rows and counting distinct prefixes are different
questions, and "the number of ROAs" is rarely the number anyone wants.

**`asn = 0` is a real value, not a parse failure.** An AS0 ROA is the signed statement *this prefix
must not be originated by anyone* — the standard way to mark unallocated or reserved space. About
0.3% of rows are AS0.

## What the loader takes, and what it leaves

Each archived day holds `roas.csv.xz` (the resolved ROA set), `repo.tar.xz` (the entire signed
repository, available back to 2011), and since 2023 `output.json.xz` and the validator's log. This
loader takes `roas.csv`, which is the part that is a table. The full repository tarballs are left
where they are — they are certificates, manifests and CRLs, and turning them into rows is a
different project.

The five current TALs (`afrinic`, `apnic`, `arin`, `lacnic`, `ripencc`) run to today. The five
`apnic-*` ones are from the years when APNIC published a trust anchor per region, and `localcert`
is a test anchor; all of them stop between 2018 and 2019 and are kept because the archive kept
them.

## Example queries

See [`queries/`](queries/).
