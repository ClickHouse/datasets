# CAIDA — the commercial shape of the internet: who is whose customer, who owns which AS

The commercial and physical structure of the internet, from CAIDA's public datasets: who is whose
customer, who owns which AS, which prefix each AS announced on each day, and which networks meet
in which buildings.

- Source: <https://publicdata.caida.org/datasets/> — anonymous HTTP, no login or agreement
- Coverage: AS relationships from 1998, AS-to-organisation from 2004, prefix-to-AS daily from
  2005, IXP snapshots from 2018
- Updates: daily (prefix2as is daily; the rest are monthly to quarterly)
- License: CAIDA's public datasets are free to use with attribution; cite the dataset pages
  linked below. CAIDA's *restricted* datasets are not part of this — see the last section.

## Tables

| Table | Description |
|---|---|
| `caida_as_relationships` | inferred customer-provider and peer-peer edges, both inference series |
| `caida_as_organizations` | which organisation each AS belongs to, monthly |
| `caida_organizations` | the organisation side of that mapping |
| `caida_prefix2as` | prefix → origin AS as RouteViews saw it, daily |
| `caida_ixps` | internet exchange points |
| `caida_ixp_members` | which ASes are present at which exchange |
| `caida_ixp_facilities` | which exchanges are in which buildings |
| `caida_facilities` | colocation facilities, with coordinates |
| `caida_facility_organizations` | the companies that run them |
| `caida_locations` | the GeoNames places those coordinates refer to |
| `caida_files` | the load ledger |

## What this is for

The routing graph is public — every BGP announcement is. The *commercial* graph is not: nobody
publishes their transit contracts. CAIDA infers it from BGP paths (a path that climbs to a tier
and comes back down implies a customer-provider edge at each end; one that stays flat implies a
peering) and has done so continuously since January 1998. That inference is the standard input to
almost all work on internet topology, and this is the whole series of it.

```sql
-- The transit hierarchy, as inferred today: who has the most customers?
SELECT as1 AS provider, count() AS customers
FROM datasets.caida_as_relationships
WHERE serial = 2 AND relationship = -1
  AND snapshot_date = (SELECT max(snapshot_date) FROM datasets.caida_as_relationships WHERE serial = 2)
GROUP BY provider ORDER BY customers DESC LIMIT 20;
```

## Reading `relationship` the right way round

`relationship = -1` means **`as1` is the provider of `as2`** — `as2` pays. `relationship = 0`
means the two peer. The direction lives in the column order, so swapping `as1` and `as2` inverts
the claim, and a query that groups by `as2` for `-1` rows is counting providers, not customers.
There is no separate direction column precisely because the sign already carries it.

**Two serials are kept, and they disagree on purpose.** `serial = 1` runs from 1998 and infers
from RouteViews alone; `serial = 2` runs from December 2015, uses a different algorithm and
records a `source` per edge. Unioning them without filtering on `serial` is averaging two methods.

## `caida_organizations` and `caida_facility_organizations` are different things

They share a word and nothing else. `caida_organizations` is the organisation side of the
AS-to-organisation mapping, built from the five RIRs' whois dumps: every holder of an AS number.
`caida_facility_organizations` is PeeringDB's list of the companies that operate colocation
facilities and exchanges: landlords. The `org_id` spaces are unrelated and must not be joined.

## `prefix2as` against `bgp_ribs`

Both answer "who announced this prefix", and they are not the same tool. `caida_prefix2as` is
already reduced — one row per prefix per day, with the origin resolved across all of a collector's
peers. [`bgp_ribs`](../bgp/) is the raw table dump, one row per prefix *per peer*, with the whole
AS path. Use this one when the question is about the address; use that one when the question is
about the path or about which peer saw what.

A prefix can have more than one origin on the same day — legitimate for anycast, and not
legitimate when it is a hijack. The source file writes those joined by underscores or commas;
`origin` keeps the field exactly as published and `asns` is it parsed, because reproducing the
file and counting multi-origin prefixes are both real needs.

## What is deliberately not here

CAIDA's **restricted** datasets — Ark traceroute, the UCSD Network Telescope, the DDoS and
passive backbone traces — require a signed acceptable-use agreement and are not under
`publicdata`. Their directories there contain only a `README.txt` and the AUA PDF. Nothing in this
loader touches them, and nothing here can be used to reconstruct them.

## Example queries

See [`queries/`](queries/).
