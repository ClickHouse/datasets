# AFLOW — three million computed inorganic compounds

AFLOW (Automatic FLOW for materials discovery) is Duke University's high-throughput DFT database,
and the largest of its kind that is openly searchable: 2,981,853 entries in November 2026. A
fiftieth of it is the ICSD's experimentally reported structures, recomputed; the rest is AFLOW's
libraries of every unary, binary and ternary decoration of its structure prototypes — mostly
compounds nobody has made, which is what makes it a map of what could exist. Every entry has its
relaxed structure, prototype label, energies and formation enthalpy and magnetization; 108,689
have a computed band gap and 5,639 elastic (AEL) and thermal (AGL) properties.

- Source: the AFLUX search API, [aflow.org/API/aflux](https://aflow.org/API/aflux/?help(general)),
  all 209 properties of every entry. AFLOW publishes no bulk export.
- License: **AFLOW's own terms, non-commercial** — "The data included within the aflow.org
  repository is free for scientific, academic and non-commercial purposes. Any other use is
  prohibited." See [`LICENSE-aflow.txt`](LICENSE-aflow.txt). They do not mention redistribution.
- Updates: monthly, one request for AFLOW's entry count; the whole database is fetched again when
  it changes, and once a year regardless.

## Tables

| Table | Rows | Description |
|---|---|---|
| `aflow_entries` | ~2.98 M | one per entry: about 50 typed columns (structure, prototype, energetics, band gap, AEL/AGL properties) and `record`, the whole entry as AFLUX returned it |
| `aflow_slices` | | the load ledger: one row per 1/256 of the database per build, with the AFLUX count it is held to |

`aflow_entries` is a ReplacingMergeTree on `auid`; count with `FINAL` until a build has been merged
(the loader merges it before the swap, so in practice the two agree). `auid` (`aflow:0a1005f96a501d7c`)
is AFLOW's id; `aurl` is where the calculation lives,
`https://aflowlib.duke.edu/AFLOWDATA/<path after the colon>`.

```sql
SELECT catalog, count() FROM datasets.aflow_entries FINAL GROUP BY catalog ORDER BY catalog
```

Catalogs: `ICSD` (about 60,000 experimental structures), `LIB1` (unaries), `LIB2` (binaries,
about 360,000), `LIB3` (ternaries, about 2.55 million) and a handful in `LIB0`. Band gaps and the
AEL/AGL elastic and thermal properties were computed mostly for the ICSD catalog.

## How it is fetched

AFLUX is a query API, not a download, so getting all of it takes some care:

- **Offset paging does not reach the end.** A page of 1,000 entries with all properties takes
  8.6 s at the start of the collection, and `paging(2900,1000)` ran into the server's 30-second
  limit and was cut off.
- **Slicing by id does.** An auid is sixteen hex digits of a hash, so `auid('aflow:0a1'*)` selects
  1/4,096 of AFLOW (704 entries, 10.6 MB), and `$paging(0)` — which AFLUX's own help recommends for
  full retrieval "with wget, curl or some other direct method" — returns all of it in about 1.5 s.

So a build is 4,096 sequential requests, one at a time with a second's pause between them, in 256
units of sixteen; each unit is inserted and recorded in the ledger before the next begins. That is
~45 GB of JSON and about five hours (measured: 72-76 s per unit). AFLUX documents no rate limit;
this is a single connection, deliberately slower than the server allows. A build is resumable,
goes into a staging table, and is swapped in only when all 256 units are there, the staged entries
(counted `FINAL`) equal the distinct entries the units fetched, and they are at least 99.9% of the
AFLUX total counted when the build began. The loader dies on the first refused request rather
than skipping a unit.

AFLUX occasionally returns an entry twice in one response (one auid in each of the two units
tested, 11,549 records for 11,548 entries); the table keeps one and the ledger records both
numbers.

## Not loaded

- The calculation files behind each entry (`files`: CONTCAR, OUTCAR, band structures, DOS, ...),
  served per entry from aflowlib.duke.edu — tens of millions of files.
- AFLOW-POCC (disordered materials), the AFLOW-CHULL convex-hull objects and the AFLOW prototype
  encyclopedia, which are separate services.

## Updates

The 12th of each month, 05:30 UTC: one AFLUX request for the total entry count. If it matches the
last build's and that build is less than a year old, nothing else happens; otherwise the whole
database is fetched again into a staging table and swapped in. A build left unfinished by a
failure is continued by the next run.
