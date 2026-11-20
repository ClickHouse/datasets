# Reverse DNS — a PTR record for every named address on the IPv4 Internet

1,297,500,072 reverse DNS names, collected over ten days in September 2023 by asking Cloudflare's
DNS-over-HTTPS resolver for the PTR record of every routable IPv4 address. This is the dataset
behind [reversedns.space](https://reversedns.space/), which renders it as a zoomable map of the
address space.

It is a snapshot and it stays one: the scan is not repeated, there is no update script, and the
`time` column records when each individual address was looked up during those ten days rather than
anything that moves.

- **Map:** <https://reversedns.space/>
- **Blog post:** [ClickHouse at FOSDEM 2025](https://clickhouse.com/blog/clickhouse-at-fosdem-2025) —
  the talk's section, with the recording embedded
- **Talk:** *rDNS Map In Your Hands*, Alexey Milovidov, FOSDEM 2025, DNS devroom —
  [event page](https://archive.fosdem.org/2025/schedule/event/fosdem-2025-6466-rdns-map-in-your-hands/) ·
  [video](https://video.fosdem.org/2025/h2213/fosdem-2025-6466-rdns-map-in-your-hands.mp4) ·
  [slides](https://presentations.clickhouse.com/2025-fosdem/dns/)
- **Source code of the map:** <https://github.com/ClickHouse/reversedns.space>

## Tables

| Table | Rows | Size | Description |
|---|---|---|---|
| `reversedns` | 1,297,500,072 | 9.02 GiB | one row per address that answered: time, ip, RCODE, PTR name, response flags |

## What is in it

| | |
|---|---|
| Scanned | 2023-09-14 08:13:31 to 2023-09-24 20:24:34 |
| NOERROR (status 0) | 1,292,323,608 — 99.60% |
| NXDOMAIN (status 3) | 5,176,464 — 0.40% |
| NOERROR but no name | 872,366 |
| DNSSEC-validated (`ad`) | 2,398,271 — 0.18% |

The rows are the addresses that **answered**, not the address space: IPv4 has 4,294,967,296
addresses and about 3.7 billion routable ones, so an address missing from the table was either
unroutable or silent. The raw scan was larger — 3.69 billion responses, 13.66 GiB compressed
against 896 GiB of JSON — and what is kept here is the parsed result.

Four of the five response flags never vary (`tc` and `cd` always false, `rd` and `ra` always true),
which is simply what a recursive resolver returns over DoH. They are kept so the import is a
faithful copy. Only `ad` carries information.

## `x` and `y`, and why the map works

Every address also has `x` and `y`: the address as a point on a 65536×65536 square. They are
`ALIAS` columns, computed from `ip` on read and costing no storage.

The mapping is `mortonDecode(2, ip)` — the Z-order curve. It deals the 32 bits of the address
alternately into two 16-bit coordinates: even-numbered bits become `x`, odd-numbered ones `y`. The
property that matters is that this keeps prefixes square. Fixing the top 16 bits of an address
fixes the top 8 bits of both coordinates, so

| prefix | shape on the plane |
|---|---|
| `/8` | one 4096×4096 quadrant |
| `/16` | one 256×256 block |
| `/24` | one 16×16 block |

A row-major layout — `x` the low 16 bits, `y` the high ones — would turn a `/16` into a single
scanline and a `/24` into an invisible dash, and the picture would be horizontal streaks. With the
Morton curve the allocation structure of the Internet shows up as nested squares, which is what
you see on the map. [`queries/06_what_x_and_y_mean.sql`](queries/06_what_x_and_y_mean.sql)
demonstrates it on four real networks.

The two `minmax` indexes on `x` and `y` make them cheap to filter on. The table is sorted by `ip`,
so any granule covers a contiguous address range, which is a bounded box in `(x, y)` — a spatial
window reads only the granules that overlap it.

The map itself is built by colouring each address from a hash of its registrable domain and
averaging the colours per pixel, so a block belonging to one organisation comes out one flat
colour. [`queries/05_render_a_tile_of_the_map.sql`](queries/05_render_a_tile_of_the_map.sql) is
that query, and it is the same one the site's tile renderer uses.

Rendering zoom 0 is a good way to check the import landed: the whole address space comes out as
nested squares, large allocations as flat blocks of one colour, and the bottom-right quadrant
solid black — 224.0.0.0/4 is multicast and 240.0.0.0/4 reserved, so neither was ever scanned.

## Searching names

`domain` carries a text index, so searching the 1.3 billion names can be a token lookup rather
than a scan. The talk's example — every host with `clickhouse` in its name — measured here:

| | matches | column data read | time |
|---|---|---|---|
| `hasToken(domain, 'clickhouse')` | 213 | 0 B | 0.0 s |
| `domain LIKE '%clickhouse%'` | 310 | 1.21 GiB | 4.4 s |

Only `hasToken` (and `hasAllTokens` / `hasAnyTokens`) reads the index; `LIKE`, `position()` and
`match()` scan the column. Zero bytes read is the proof — `EXPLAIN indexes = 1` prints no
`Indexes` section at all when there is no primary key condition, so its absence tells you nothing.

The counts differ because the tokenizer splits on non-alphanumerics: `web-01.clickhouse.cloud`
becomes `web`, `01`, `clickhouse`, `cloud`. `hasToken` matches whole tokens and so misses a name
like `myclickhousebox.example.com`, where the string is buried inside a longer label. See
[`queries/04_find_hosts_by_name.sql`](queries/04_find_hosts_by_name.sql).

## Relationship to `rdns`

The [`rdns`](../rdns/) dataset in this repository describes the same kind of data and is not the
same thing. It is a plan for a repeating full-space scan — every address, every six months,
negative answers included, with a `ttl` column — and it has never been run. This one is a single
finished scan of the addresses that answered, imported rather than collected, and it has no `ttl`
because the source did not keep one.

## Example queries

See [`queries/`](queries/).
