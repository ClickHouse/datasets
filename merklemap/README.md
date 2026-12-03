# merklemap — DNS records of 700 million hostnames from certificate transparency, October 2024

MerkleMap's DNS records database: every hostname MerkleMap had seen in a certificate transparency
log, resolved for thirteen record types on 2024-10-22 and 23 - A, AAAA, CAA, HTTPS, MX, NAPTR, NS,
PTR, SOA, SRV, SVCB, TLSA and TXT. More than 700 million hostnames and over 4 billion records:
where each name points, who hosts its DNS and its mail, which certificate authorities it allows,
its SPF and verification TXT records, and the CNAME chains in front of it. Because the names come
from certificates, it reaches deep subdomains that no zone file or top list contains.

- Source: [MerkleMap](https://www.merklemap.com), DNS records database of 2024-10-25,
  `merklemap_dns_records_database_25_10_2024.jsonl.xz` (41 GiB, 417.6 GiB as JSON lines).
  MerkleMap serves it only to signed-in users, so the loader reads the copy mirrored in this
  collection's raw bucket (`raw/merklemap/`).
- Updates: none. This is one snapshot; MerkleMap has not published another as a file.

## License

**CC BY-NC-SA 4.0** — non-commercial, share-alike, attribution required. That is MerkleMap's
license for the database ([`LICENSE-merklemap.md`](LICENSE-merklemap.md), full text in
[`CC4.0-BY-NC-SA.md`](CC4.0-BY-NC-SA.md)); commercial use needs a license from MerkleMap. This
collection redistributes the data under those terms; it does not change them. If you use it,
credit MerkleMap and link to <https://www.merklemap.com>.

## Tables

| Table | Rows | Description |
|---|---|---|
| `merklemap_dns` | ~2 B | One row per (hostname, record type) asked: the answer or the error |
| `merklemap_loads` | ~70 | The load ledger, one row per chunk of the source file |

The source has one JSON line per hostname holding a list of query results; a row here is one of
those results. For an answer, `error` is empty and `values` holds the records of the type asked
for, with `cname` the CNAME chain the resolver followed to reach them. Records of yet another type
in the same answer would go to `other`, which is empty in practice. For an error, `error` is the
resolver's message (`Server Failure`, `Non-Existent Domain`) and the arrays are empty.

Every hostname has an `A` row. The other types have a row only when the scan got an answer or an
error: a type that returned no data (NOERROR, NODATA) is simply absent, as in the source, so
"no `MX` row" means "no MX records", not "not asked".

The table is sorted by `domain`, the registrable domain (`cutToFirstSignificantSubdomain`), so
`WHERE domain = 'example.com'` is fast and `WHERE hostname = 'www.example.com'` alone reads the
whole hostname column: add the domain. `values` has a bloom filter index, which makes reverse
lookups such as `has(values, '192.0.2.1')` skip most of the table.

## Example queries

See [`queries/`](queries/).
