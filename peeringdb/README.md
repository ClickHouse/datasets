# PeeringDB — the address book the interconnection economy runs on

The address book the interconnection economy runs on: every network, exchange, facility and
carrier registered in PeeringDB — one snapshot a day since 2016.

- Source: <https://publicdata.caida.org/datasets/peeringdb-v2/> (CAIDA's daily archive of
  <https://www.peeringdb.com>)
- Coverage: 2016 to today, ~3,600 daily dumps, ~800 million rows across twelve entity tables
- Updates: daily
- License: PeeringDB data is published under CC-BY 4.0; CAIDA archives it with attribution.

## Tables

| Table | Description |
|---|---|
| `peeringdb_networks` | one network: AS number, peering policy, traffic band, declared prefix limits |
| `peeringdb_organizations` | the companies behind them |
| `peeringdb_facilities` | colocation buildings, with coordinates |
| `peeringdb_ixps` | internet exchange points |
| `peeringdb_ixlans` | the peering LANs of each exchange |
| `peeringdb_ix_prefixes` | the address ranges those LANs use |
| `peeringdb_net_ixlans` | which networks are on which LAN, with their addresses and port speeds |
| `peeringdb_net_facilities` | which networks are in which buildings |
| `peeringdb_ix_facilities` | which exchanges are in which buildings |
| `peeringdb_carriers`, `peeringdb_carrier_facilities` | the transport between buildings |
| `peeringdb_campuses` | groups of facilities cross-connectable as one site |
| `peeringdb_files` | the load ledger |

## Why the archive and not the API

PeeringDB serves the present. CAIDA has kept a dump a day since 2016, which turns an address book
into a ten-year record of how interconnection actually changed — networks appearing, exchanges
growing, policies shifting from Selective to Open. The live API is not used at all here: taking
today from the same archive as every other day keeps one code path and one definition of what a
snapshot is.

## It is self-reported, and that is the point

Nothing in PeeringDB is measured. A network's traffic band, its ratio, its peering policy and its
declared maximum prefix counts are all what the operator typed in — a statement of intent to peer,
addressed to other operators. That makes it the wrong source for "how much traffic does this
network carry" and the right source for "who is willing to peer, and where".

The gap between the declaration and the measurement is itself a question:

```sql
-- What networks say they announce, against what they actually announce.
SELECT n.asn, n.name, n.info_prefixes4 AS declared,
       count() AS actually_announced
FROM datasets.peeringdb_networks AS n
INNER JOIN datasets.caida_prefix2as AS p ON has(p.asns, n.asn)
WHERE n.snapshot_date = (SELECT max(snapshot_date) FROM datasets.peeringdb_networks)
  AND p.snapshot_date = (SELECT max(snapshot_date) FROM datasets.caida_prefix2as)
  AND p.family = 4 AND n.info_prefixes4 > 0
GROUP BY n.asn, n.name, declared
ORDER BY actually_announced DESC LIMIT 25;
```

**Presence is not peering.** Two networks on the same LAN are in a position to exchange traffic
directly; whether they do is not public anywhere. `peeringdb_net_ixlans` gives the denominator,
not the answer.

## What is deliberately left out

PeeringDB's `poc` table — points of contact — holds the **names, email addresses and phone numbers
of individual people** at each network. It is not loaded, and the role contact fields on the
facility and exchange records (`sales_email`, `tech_phone` and the rest) are dropped for the same
reason. Everything kept here is about organisations, networks, exchanges and buildings. The
monitor asserts that no table matching `peeringdb%poc%` exists, so this cannot regress quietly.

## Example queries

See [`queries/`](queries/).
