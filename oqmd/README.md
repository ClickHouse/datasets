# OQMD — the Open Quantum Materials Database, loaded from its MySQL dump without MySQL

The Open Quantum Materials Database (Chris Wolverton's group, Northwestern University) holds DFT
calculations of 1.4 million inorganic materials: every crystal structure of the Inorganic Crystal
Structure Database that can be calculated, and hundreds of thousands of hypothetical ones made by
decorating known structure types with other elements. For each, the relaxed structure, the total and
formation energy, the distance from the convex hull of stability, the band gap and the magnetic
moment — and, because the source is the database itself, every intermediate calculation behind them.

## Tables

`oqmd` is the table to start from: one row per material, as the OQMD website shows it. The `oqmd_*`
tables are the database's own tables, as the dump has them.

| Table | Rows (v1.8) | Description |
|---|---|---|
| `oqmd` | 1,407,395 | one row per formation energy of the standard fit: entry, composition, symmetry, relaxed lattice and atoms, energies, hull distance, band gap |
| `oqmd_entries` | 1,407,285 | the entries: path, label (e.g. `icsd-18189`), prototype, duplicates |
| `oqmd_calculations` | ~4.5 M | every VASP calculation: step, input/output structure, energy, band gap, magnetisation, INCAR settings |
| `oqmd_formation_energies` | 2,256,458 | formation energies and hull distances under three fits (`standard`, `nothing`, `everything`) |
| `oqmd_structures` | ~8.4 M | every structure: lattice vectors, stress, space group, energy |
| `oqmd_atoms` | 88,886,877 | every atom of every structure: element, fractional coordinates, force, moment, charge |
| `oqmd_compositions` | ~3.2 M | compositions, with generic formula and mass |
| `oqmd_expt_formation_energies` | 5,886 | experimental formation energies, for comparison |
| `oqmd_spacegroups`, `oqmd_elements`, `oqmd_prototypes`, `oqmd_reference_energies`, `oqmd_hubbards` | small | reference tables |
| `oqmd_publications`, `oqmd_journals` | ~266 k, 1,684 | literature references of the ICSD structures |
| `oqmd_meta_data`, `oqmd_entries_meta_data` | ~86 k, ~3 M | keywords and tags on entries |
| `oqmd_loads` | 17 | the ledger: the release loaded and the rows of each table |

Row counts marked ~ are from counting the dump's INSERT tuples; the rest are exact.
Expected size in ClickHouse, extrapolated from a 20,000-row load of each table: about 5 GiB, two
thirds of it `oqmd_atoms`.

How the tables connect: `oqmd_formation_energies.entry_id` and `.calculation_id` →
`oqmd_calculations.output_id` → `oqmd_structures.id` ← `oqmd_atoms.structure_id`. That is the join
the `oqmd` table is built from, for `fit_id = 'standard'`.

The column names of `oqmd` are shared with [`alexandria`](../alexandria/) and [`gnome`](../gnome/):
`formula`, `elements`, `nelements`, `nsites`, `spacegroup`, `lattice` (3x3, rows are the lattice
vectors), `species`, `positions` (fractional), `energy_per_atom`, `formation_energy`, `e_above_hull`,
`band_gap`. Four differences to know:

- OQMD's own hull distance is `stability`, negative for hull phases (by how far they beat their
  competitors); `e_above_hull` is `greatest(stability, 0)`, as in the other two.
- `formula` is qmpy's (elements alphabetical, `Cl1Na1`), not pymatgen's (`NaCl`). To join with the
  other databases, rebuild a key from `species` — `queries/05_oqmd_and_alexandria.sql` shows how.
- Formation energies are measured from OQMD's fitted elemental references, so they are shifted
  against Alexandria's and GNoME's by a per-element constant.
- `is_duplicate` marks entries that are the same crystal as another entry; the website lists only
  the others. Most questions want `WHERE NOT is_duplicate`.

## Where it comes from

The download page, [oqmd.org/download](https://oqmd.org/download/), links a MySQL dump of every
release: `https://static.oqmd.org/static/downloads/qmdb__v1_8__022026.sql.gz`, 21 GB, February 2026.

**No MySQL server is needed.** `split.awk` reads the decompressed dump once and cuts it at
mysqldump's `-- Table structure for table` comments into a zstd file per wanted table; ClickHouse's
`MySQLDump` input format then reads each one directly — the `CREATE TABLE` gives it the columns, the
`INSERT`s the rows, matched by name. The dump decompresses to about 120 GB, 94 GB of which is the
`dos` table; splitting takes about 13 minutes and leaves 2.6 GB of zstd files for the tables loaded.
The `oqmd` table is built from those files in clickhouse-local (about a minute and a half), so the
shared writer never holds the joins.

Not loaded: `dos` (the densities of states of 4.9 million calculations, as serialised text, 94 GB),
`sites` (the atoms again, grouped by site), the `*_element_set` / `*_species_set` link tables (they
restate what `composition` and the atoms already say), and the Django, account, job and analytics
tables of the website.

## License

[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) (the download page: "The data in OQMD is
licensed under CC-BY 4.0"). Cite Saal et al., *JOM* 65, 1501 (2013) and Kirklin et al.,
*npj Comput. Mater.* 1, 15010 (2015).

## Updates

Monthly, on the 5th at 06:00 UTC: the download page is read, the highest version linked is taken, and
its name, size, ETag and date are compared with the ledger. Releases are roughly yearly (v1.6 November
2023, v1.7 May 2025, v1.8 February 2026); a new one reloads every table — about an hour: 12 minutes
to download, 13 to split, the rest to load. The populate needs about 25 GB of local disk while it runs.

## Checks

`monitor/run.sh`: row counts; every table against the ledger; one release; unique keys; `oqmd`
equal to the standard formation energies; structures with atoms; site arrays the length of `nsites`;
space groups known; `e_above_hull` consistent with `stability`; the share of hull phases (about 7%);
and rock-salt NaCl (entry 3735, ICSD 18189) at -2.05 eV/atom in Fm-3m, next to the hull.
