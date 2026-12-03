# icij_offshore_leaks — the Panama, Paradise and Pandora Papers as a graph

ICIJ's Offshore Leaks Database: 810,000 offshore companies, foundations and trusts, the 770,000
people and companies behind them, the law firms and agents that set them up, and their
addresses — from five investigations: the Offshore Leaks (2013), the Bahamas Leaks (2016), the
Panama Papers (2016), the Paradise Papers (2017) and the Pandora Papers (2021). Two million nodes
and 3.3 million relationships.

- Source: [offshoreleaks.icij.org](https://offshoreleaks.icij.org/pages/database), the CSV export
  [`full-oldb.LATEST.zip`](https://offshoreleaks-data.icij.org/offshoreleaks/csv/full-oldb.LATEST.zip)
  (73 MB)
- License: **Open Database License 1.0** for the database, **CC BY-SA 3.0** for its contents.
  In ICIJ's words: "The ICIJ Offshore Leaks Database is licensed under the Open Database License
  and its contents under Creative Commons Attribution-ShareAlike license. Always cite the
  International Consortium of Investigative Journalists when using this data." Both texts are in
  [LICENSE-icij.txt](LICENSE-icij.txt).
- Updates: weekly check of the export's ETag; a full rebuild when ICIJ regenerates it (the copy
  loaded is dated 2026-11-26)

ICIJ's own caveat belongs with the data: there are legitimate uses for offshore companies and
trusts, and the database does not suggest that the people and companies in it have broken the law
or acted improperly.

## Tables

| Table | Rows (2026-11-26 export) | Description |
|---|---|---|
| `icij_offshore_leaks_nodes` | 2,017,662 | 814,344 entities, 771,315 officers, 26,768 intermediaries, 402,246 addresses, 2,989 other |
| `icij_offshore_leaks_relationships` | 3,339,267 | start node → end node: officer_of, intermediary_of, registered_address, same_name_as, ... |
| `icij_offshore_leaks_files` | 6 per build | each CSV of the export, its record count, and the export's date and ETag |

66 MB compressed.

## The graph

Every node has a `node_id`; relationships go from `node_id_start` to `node_id_end`. An officer is
`officer_of` an entity, with the role in `link` (shareholder of 589,938 times, director of
457,922, then secretary, beneficiary, nominee, ...); an intermediary is `intermediary_of` it; an
entity has a `registered_address`. ICIJ also links records it believes are the same person or
company across leaks — `same_name_as`, `similar`, `same_as`, `probably_same_officer_as` —
which is how one person shows up in the Panama Papers and the Paradise Papers alike.

```sql
SELECT o.name AS officer, r.link, e.name AS entity, e.jurisdiction_description, e.leak
FROM datasets.icij_offshore_leaks_relationships AS r
JOIN datasets.icij_offshore_leaks_nodes AS o ON o.node_id = r.node_id_start
JOIN datasets.icij_offshore_leaks_nodes AS e ON e.node_id = r.node_id_end AND e.node_type = 'entity'
WHERE r.rel_type = 'officer_of' AND o.name ILIKE '%mossack%'
```

A node id is in two files when the graph gives the node two labels — 1,139 are both an officer
and an intermediary — so the nodes table has a row for each and its key is
`(node_id, node_type)`; join with `node_type` when the role matters.

Mossack Fonseca's year-by-year business is in the Panama Papers' incorporation dates
([queries/04](queries/04_rise_and_fall_of_a_law_firm.sql)): it peaked at 13,246 new companies
in 2005, and nine in ten of those incorporated before 2000 have since been struck off.

## Joins

- [opensanctions](../opensanctions/README.md): officer and entity names against sanctioned and
  politically exposed people and companies; the opensanctions queries match the two.
- [gleif](../gleif/README.md): offshore entity names against registered legal entities.

Names are as the leaked records spell them — upper case, with and without titles and
punctuation, sometimes one person under several spellings — so an exact join finds only what is
spelled identically; normalise both sides first, and treat a match of names as a lead, not an
identification.

## How the load works

clickhouse-local reads each CSV straight out of the zip. Each file's header is checked against
the one the loader expects, and the columns are then read by position; every file is counted on
its own as well, and each table must hold exactly the records of its files before it is swapped
in. The ledger row is written after both swaps, so a rebuild cannot double-count.

Traps in the source, measured on the 2026-11-26 export:

- **Values span lines**: nodes-entities.csv is 814,617 lines for 814,344 records.
- **Dates** are `23-MAR-2006`, back to 1905 for real ones, so they are Date32, not Date. A few
  are typos and kept as given (years 199, 2812, 5015). Relationship dates also come as
  `1995-06-10`, `1996`, `OCT-2019`, `*`, and 12,361 as `07/04/2005` with nothing to say whether
  the day or the month comes first; those stay NULL in `start_date`/`end_date`, and the text is in
  `start_date_text`/`end_date_text`.
- **Countries are lists** (`VGB;IDN`), stored as arrays. For 9,061 Pandora and Paradise officers
  the codes and the names do not have the same number of elements.
- **518,982 relationships (16%) have no source** in the export; the nodes at either end always do.
- `jurisdiction` is ICIJ's own code (`BVI`, `SAM`, `BAH`), not ISO; `jurisdiction_description` is
  the name. Half the Offshore Leaks entities are `Undetermined`.

Nothing is left out: every column of every file is loaded.
