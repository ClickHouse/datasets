# IP to AS — three independently built mappings from address to autonomous system

Three independently built mappings from address to autonomous system, kept side by side.

- Sources: [iptoasn.com](https://iptoasn.com/) (public domain), [bgp.tools](https://bgp.tools/)
  (`table.jsonl`), [DB-IP](https://db-ip.com/db/download/ip-to-asn-lite) IP-to-ASN Lite (CC BY 4.0)
- Coverage: **from the day this was first loaded onward** — see below
- Updates: daily (DB-IP monthly)
- License: iptoasn is public domain; DB-IP Lite is CC BY 4.0 and must be attributed to DB-IP;
  bgp.tools asks for a descriptive User-Agent, which the loader sends.

## Tables

| Table | Description |
|---|---|
| `ip2asn_ranges` | iptoasn: contiguous ranges with the AS name and country, daily |
| `ip2asn_prefixes` | bgp.tools: every prefix with its origin and a propagation count, daily |
| `ip2asn_dbip` | DB-IP: a second, independently built range mapping, monthly |
| `ip2asn_files` | the load ledger |

## There is no history, and that is why this exists

None of the three publishes an archive. iptoasn and bgp.tools serve only the present; DB-IP keeps
the current month and the previous one. Every other dataset in this collection could be backfilled
from someone else's archive — this one cannot, so it accumulates a day at a time from whenever it
was first run, and every day not captured is gone.

If you need the deep history of which AS announced an address, it is in
[`bgp_ribs`](../bgp/), [`caida_prefix2as`](../caida/) and [`rir_delegations`](../rir_delegations/),
all of which go back decades.

## Which of the four to use

| question | table |
|---|---|
| what did every peer see, with the whole path? | `bgp_ribs` |
| which AS originated this prefix on this day, since 2005? | `caida_prefix2as` |
| who was this block *allocated to*, since 2003? | `rir_delegations` |
| what AS is this address in, right now, with a name? | `ip2asn_ranges` |

`ip2asn_ranges` is the convenience form: contiguous ranges rather than CIDR prefixes, with the AS
name and country attached, so a lookup is one comparison and no join.

```sql
SELECT asn, country, description
FROM datasets.ip2asn_ranges
WHERE snapshot_date = (SELECT max(snapshot_date) FROM datasets.ip2asn_ranges)
  AND range_start <= toIPv6('::ffff:8.8.8.8') AND range_end >= toIPv6('::ffff:8.8.8.8');
```

## Three things to know

**`asn = 0` is a value in `ip2asn_ranges`, not a failure.** The ranges tile the entire address
space, including the parts nobody routes; those rows carry `asn = 0`, `description = 'Not routed'`
and `country = 'None'` — which is information, and is why `country` is the string `'None'` rather
than empty.

**`hits` in `ip2asn_prefixes` is not available anywhere else here.** It is how many of bgp.tools'
vantage points saw the prefix, and it is the cheapest available proxy for how widely a route
actually propagated — a prefix seen by three vantage points and one seen by three thousand are
very different claims.

**Keeping two range mappings is deliberate.** iptoasn and DB-IP are built differently and
disagree; a disagreement between two independent mappings of the same address is worth being able
to see, and the monitor asserts they stay broadly in line so that a parsing regression in either
shows up as a divergence rather than as a plausible-looking table.

## Example queries

See [`queries/`](queries/).
