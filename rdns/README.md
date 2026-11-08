# Reverse DNS of the IPv4 address space — PTR records for 3.7 billion routable addresses

PTR records for every routable public IPv4 address (about 3.7 billion), resolved through Cloudflare's
DNS-over-HTTPS resolver. Every address has a row per scan, including negative answers, so the table also
tells which parts of the address space have no reverse names at all. `x`/`y` alias columns give the
Morton (Z-order) coordinates of an address for map-like visualizations.

- Source: https://cloudflare-dns.com/dns-query (`type=PTR`)
- Updates: a new full scan every six months (each takes a few weeks); scans are distinguished by `time`

## Tables

| Table | Rows | Description |
|---|---|---|
| `rdns` | 3.7 B per scan | (time of scan, ip, DNS status, domain, ttl) |

## Example queries

See [`queries/`](queries/).
