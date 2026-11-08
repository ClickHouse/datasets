# RIR delegated statistics — who holds every IP block and AS number, daily since 2003

Who holds every IPv4 block, IPv6 block and AS number on the internet — every day since 2003, from
all five Regional Internet Registries.

- Source: the daily `delegated-<rir>-extended` files published by
  [AFRINIC](https://ftp.afrinic.net/pub/stats/afrinic/),
  [APNIC](https://ftp.apnic.net/stats/apnic/),
  [ARIN](https://ftp.arin.net/pub/stats/arin/),
  [LACNIC](https://ftp.lacnic.net/pub/stats/lacnic/) and
  [RIPE NCC](https://ftp.ripe.net/pub/stats/ripencc/)
- Coverage: 2003 to today for most registries, ~40,000 daily files, ~11 billion rows
- Updates: daily
- License: the registries publish these files for public use; see each RIR's own terms. The data
  is registration metadata, not personal data — holders appear as an opaque id, not a name.

## Tables

| Table | Description |
|---|---|
| `rir_delegations` | one resource, as one registry listed it on one day |
| `rir_delegation_files` | the load ledger, one row per registry-month, naming the days loaded |

## This is the authoritative history, and it exists nowhere else as a table

Every registry publishes a complete list of its delegations once a day, in the
[RIR Statistics Exchange Format](https://www.nro.net/wp-content/uploads/nro-extended-stats-readme5.txt).
The files are small and public, and each one is only a snapshot — but twenty-three years of them,
side by side, is the record of how the address space was actually handed out, transferred and
exhausted. That record is what nobody offers queryable.

```sql
-- The IPv4 runout, as the registries recorded it.
SELECT toStartOfYear(snapshot_date) AS year, registry,
       sum(value) FILTER (WHERE status = 'available') AS free_addresses
FROM datasets.rir_delegations
WHERE resource_type = 'ipv4' AND toDayOfYear(snapshot_date) = 1
GROUP BY year, registry ORDER BY year, registry;
```

## A row is a snapshot, not an event

The same /19 appears once a day for as long as it stays delegated, which is what makes the history
answerable: a block changing country, a transfer moving it between registries, an allocation
appearing or disappearing are all *differences between consecutive days*. The sort key puts every
day of one resource next to each other so that reading one resource's history is a range scan:

```sql
SELECT snapshot_date, registry, country, status
FROM datasets.rir_delegations
WHERE resource_type = 'ipv4' AND start_ip = toIPv6('::ffff:2.56.248.0')
ORDER BY snapshot_date;
```

Collapsing snapshots into validity intervals is usually what you want before joining this to
anything else:

```sql
SELECT registry, country, status, min(snapshot_date) AS valid_from, max(snapshot_date) AS valid_to
FROM datasets.rir_delegations
WHERE resource_type = 'asn' AND start_asn = 13335
GROUP BY registry, country, status, opaque_id
ORDER BY valid_from;
```

## Three traps in the format

**`value` means three different things.** For `ipv4` it is a *count of addresses*, not a prefix
length, and not necessarily a power of two — an old ARIN block can be any count. For `ipv6` it is
the prefix length. For `asn` it is how many consecutive AS numbers the row covers.
`prefix_length` is derived where it is meaningful and `0` where it is not, which for IPv4 is about
1% of rows.

**AFRINIC wrote AS numbers in "asdot".** In its older files AS327681 appears as `5.1`, meaning
5 × 65536 + 1. A plain integer parse of that yields `0`, which would silently collapse every
32-bit ASN of those years onto AS0. The loader expands it, and the monitor asserts that no AS
number is zero — because nothing else would notice.

**`country` is the country of the organisation the registry billed.** It is not where the
addresses are used, it never was, and it is not a geolocation source. Treat it as a registration
fact about the holder.

## Loading

A unit of work is a registry-month: a day is only ~260,000 rows, and 40,000 inserts of that size
would spend their time on round trips. The current month is never finished, so the ledger records
*exactly which days* each month has loaded and the loader takes only the difference. Nothing is
deleted and nothing is read twice, so the data table needs no deduplicating engine — and a
`ReplacingMergeTree` here would be a trap, because its sort key would have to be unique across
eleven billion rows for it to be anything other than a silent eraser.

Nothing about the files' naming is consistent between registries: plain, `.gz` or `.bz2`, with or
without an `-extended` variant (which adds `opaque_id`, and only exists from about 2011), recent
months flat and older ones under `archive/<year>/` for ARIN and LACNIC. The loader lists each year
directory once instead of encoding any of that, preferring extended over plain and compressed over
not.

## Example queries

See [`queries/`](queries/).
