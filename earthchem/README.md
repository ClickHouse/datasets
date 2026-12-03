# earthchem — PetDB 2.0: every published geochemical analysis of igneous and metamorphic rock in EarthChem's synthesis

[PetDB](https://earthchem.org/petdb) is the geochemical synthesis database of
[EarthChem](https://earthchem.org), run at Columbia University's Lamont-Doherty Earth Observatory with
NSF funding. It started in 1996 as the petrological database of the ocean floor (mid-ocean ridge
basalts, abyssal peridotites, back-arc and seamount lavas, drill cores) and has grown into a
compilation of igneous and metamorphic rocks worldwide: whole-rock, volcanic glass, mineral and
melt-inclusion analyses, isotope ratios and radiometric ages, each tied to the sample, its location
and classification, and the paper that published it.

This dataset is the whole of it, as the PetDB 2.0 API serves it: about **756,000 analyses** and
**7.3 million values** (measured 2026-11-29).

| table | rows | what |
|---|---|---|
| `earthchem_analyses` | ~756,000 | one analysis ("batch"): one material of one sample, one method, one paper - with the sample, its location and classification, the dataset and the citation inline |
| `earthchem_values` | ~7.3 million | one measured quantity of one analysis: an oxide, trace element, isotope ratio, age, temperature, mode... with unit, uncertainty and method |
| `earthchem_loads` | one per reload | when, how many analyses and values, and the API's own count at the time |

## Source

The PetDB 2.0 search API, **https://api.earthchem.org/v5/search/results**, which is what the
[PetDB 2.0 web application](https://earthchem.org/petdb) calls. No key, no registration.

- **The old routes are gone.** The EarthChem Portal (portal.earthchem.org, which also federated
  NAVDAT, USGS and a GEOROC mirror) and the original PetDB interface (search.earthchem.org) were
  taken offline in 2025-2026 "due to recently identified critical security vulnerabilities
  affecting PHP", with no date for their return (their service notices, read 2026-11-29). SedDB,
  the sediment database, was folded into the portal and is not available anywhere else. So this
  dataset is PetDB (plus the EarthD ages and tephra the same index serves), not the portal's
  federation; GEOROC is a dataset of its own in this collection.
- **One record per analysis, with its values embedded.** Each record of the API is a batch with
  some sixty fields of sample, method and citation metadata and a `variables` list of the numbers.
  The loader splits that into the two tables; everything else of the record is kept in
  `earthchem_analyses.raw`.
- **Paging is a cursor on the batch id**, `afterKey=<batchId>`, in batchId order. A batch id is 32
  hex characters, so the load is 256 independent shards by the first two (`afterKey=ab` starts at
  the first id beginning `ab`). About 2,950 analyses each.
- **A request costs 13-23 seconds whatever its size** - the time is the query, not the transfer -
  and the gateway gives up at 30 s: `size=5000` took 23 s and `size=10000` was a 504. The loader asks
  for 4,000, so most shards are one request: about 260 requests for the whole database, some forty
  minutes at two at a time.
- **The `count` is an estimate.** The API answered 752,534 with a page size given and 772,804
  without one, a minute apart; it is an Elasticsearch cardinality. The crawl's own count is the
  real one; the API's is used only as a band (the swap refuses a crawl more than 5% short, the
  monitor a table more than 5% away).
- **Units.** `value` is as published, in `unit`; `display_value` is the API's conversion to the
  unit PetDB displays for that quantity (wt% for oxides, ppm for traces). Compare across papers on
  the display value.

## License and citation

EarthChem publishes no single license for the PetDB synthesis. Its
[terms of use](https://earthchem.org/legal/terms-of-use/) (October 2025) say that "use of digital
materials obtained from our systems are licensed under varying Creative Commons licenses. You may
browse freely, but you may not circulate or publish materials you obtained from this site if you do
not accept the terms of providing adequate citation", and that downloads from a synthesis database
should be cited by URL and date. So: redistributed here on condition of citation. Cite PetDB as

> PetDB Database, https://earthchem.org/petdb, accessed on the date in `earthchem_loads.loaded_at`.
> Lehnert, K., Su, Y., Langmuir, C., Sarbas, B., Nohl, U. (2000), A global geochemical database
> structure for rocks, Geochem. Geophys. Geosyst. 1, 1012, doi:10.1029/1999GC000026.

and, as EarthChem asks, the original papers: every analysis carries its `citation_doi`,
`citation_authors`, `citation_title` and journal.

## Loading

`populate/run.sh` reads all 256 shards into a pair of staging tables and swaps them in only when
every shard is in, the staged counts equal what the shards read, no batch id repeats, the total is
within 5% of the API's estimate, and it is not more than 10% below the previous load. Each shard's
insert has a query id fixed per run and shard; `drop_parts_of` undoes it before a retry, and a
shard's ledger file is written only after its insert has been counted. An interrupted run keeps its
staging tables and resumes with the shards still missing. A source that answers 403 or 429 stops
the run at once (a marker file all workers check) rather than walking the queue.

`update/run.sh` does the same on the 3rd of every month. PetDB has no releases and no change feed,
and records are corrected in place, so a full reload is the only faithful update, and at forty
minutes it is cheap.

Environment: `EARTHCHEM_JOBS` (shards in flight, default 2), `EARTHCHEM_SHARDS` (only these shards,
for smoke tests: such a run stages and never swaps), `EARTHCHEM_ALLOW_SHRINK=1` (accept a reload
more than 10% smaller than the last).

## Example

```sql
-- The average mid-ocean ridge basalt glass, by ridge
SELECT f.name AS ridge, uniqExact(a.batch_id) AS analyses,
       round(avgIf(v.display_value, v.variable = 'MgO'), 2) AS MgO
FROM earthchem_analyses AS a ARRAY JOIN a.geo_features AS f
INNER JOIN earthchem_values AS v ON v.batch_id = a.batch_id
WHERE a.analyzed_material = 'GLASS' AND f.type = 'SPREADING_CENTER' AND v.variable_group = 'MAJ'
GROUP BY ridge ORDER BY analyses DESC LIMIT 10;
```

More in [`queries/`](queries/).
