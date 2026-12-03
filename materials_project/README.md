# Materials Project — computed properties of 280,000 inorganic crystals

The [Materials Project](https://materialsproject.org) runs density-functional theory on every
inorganic crystal it can find or imagine, and publishes what comes out: the relaxed structure, how
stable it is against everything else in its chemical system, its band gap, its magnetism, and for
subsets its full elastic tensor, its dielectric response and its performance as a battery
electrode. It is the reference most computational materials science starts from: 280,159
materials in build 2026.09.28, of which 49,305 match an experimentally reported structure and the
rest are predictions — 116,948 of them from Google DeepMind's GNoME.

- Source: the public AWS Open Data bucket [`s3://materialsproject-build`](https://materialsproject-build.s3.amazonaws.com/index.html)
  (us-east-1, anonymous), `current-build/collections/<collection>/`, which holds the builds behind
  the MP API as Delta Lake tables ([MP docs](https://docs.materialsproject.org/downloading-data/aws-opendata))
- License: **two of them** — CC BY 4.0 for MP's own data, **CC BY-NC 4.0 (non-commercial)** for the
  GNoME materials; every table that holds both says which in its `license` column. See
  [`LICENSE-materials-project.txt`](LICENSE-materials-project.txt)
- Updates: weekly check of each collection's Delta log; a collection is reloaded whole when its
  live files change (MP releases a database version every few months)

## Tables

| Table | Rows | Description |
|---|---|---|
| `materials_project_summary` | 280,159 | one per material: structure, symmetry, energetics and stability, band gap, magnetism, moduli, dielectric and surface properties, ICSD ids |
| `materials_project_thermo` | 488,513 | one per material per functional scheme (GGA/GGA+U, r2SCAN, mixed): formation energy, energy above hull, decomposition products |
| `materials_project_elasticity` | 13,283 | the full 6x6 elastic and compliance tensors, moduli, sound velocities, Debye temperature |
| `materials_project_insertion_electrodes` | 6,847 | battery electrodes: working ion, voltage profile, capacity, specific energy, volume change |
| `materials_project_robocrys` | 269,081 | a paragraph of English describing each crystal structure, with its mineral prototype |
| `materials_project_builds` | | the load ledger: one row per collection per build, with the Delta log's own row counts |

The 2026.09.28 build is about 630 MiB in ClickHouse (2.8 GiB of it uncompressed is `summary`,
mostly the pymatgen JSON of each structure) and loads in under a minute.

## Identifiers: mp-149 is now mp-aaaaaaft

Since database version 2026.04.13 MP stores ids as base-26 letters, zero-padded to eight
(`a` = 0 … `z` = 25): silicon, cited for a decade as **mp-149**, is `mp-aaaaaaft` in the bucket.
The website and API accept both; the raw data has only the new form. Every table keeps MP's
`material_id` and adds **`legacy_material_id`** (`mp-149`), decoded here for every id up to
mp-3347529 — MP's cut-off, after which materials have only the alphabetical form — and the
summary table also has `material_number` (149). Join tables on `material_id`; search for a paper's
material by `legacy_material_id`.

```sql
SELECT material_id, formula_pretty, spacegroup_symbol, band_gap, energy_above_hull
FROM datasets.materials_project_summary WHERE legacy_material_id IN ('mp-149', 'mp-19017', 'mp-66')
```

## Two licenses in one table

The materials from GNoME (Merchant et al., Nature 2023) are licensed **CC BY-NC 4.0**, the rest
CC BY 4.0. They are mixed in `summary`, `thermo` and `robocrys` (none of the GNoME materials has an
elastic tensor or an electrode yet), and the `license` column says which: `BY-C` or `BY-NC`. For a
commercially usable subset, add `WHERE license = 'BY-C'`. The ClickHouse collection redistributes
the BY-NC part under its own terms; it does not make it any less non-commercial.

## Where it comes from, and what was left out

MP's own bucket documents the layout as "still in flux", and it is a lakehouse rather than a file
dump: each collection is a Delta table, rewritten whole by delta-rs at each build. A directory
listing is **not** the table — `insertion-electrodes/` holds a stale parquet file the log has
removed, and a glob reads every electrode twice. `delta_files.py` replays each `_delta_log`, the
loader reads exactly the live files, and the staged count must equal the log's own `numRecords`.

Five collections of the build are loaded. Left out:

- `materials` (1.15 GB): every structure each material has ever had, initial and relaxed, and the
  task ids behind them. `summary` carries the final structure.
- `electronic-structure`, `magnetism`, `dielectric`, `piezoelectric`, `oxidation-states`: the
  headline numbers are already in `summary`; the band-structure and DOS objects themselves (the
  `objects/` prefix, tens of GB) are not loaded.
- `bonds`, `chemenv`, `alloys`, `conversion-electrodes`, `provenance`, `absorption`, `task-validation`:
  candidates for a second pass.
- From the loaded collections: `thermo.entries` (every ComputedStructureEntry with its full
  calculation parameters), `elasticity.fitting_data` (raw strains and stresses), the band-structure
  and DOS sub-documents of `summary`, and `elasticity.young_modulus`, which is null in every row.
- The `materialsproject-parsed` bucket (per-calculation VASP outputs, charge densities: terabytes)
  and `materialsproject-raw`.

Source quirks the tables keep or repair:

- `robocrys` holds 1,000 materials twice, identical documents written hours apart; the newest is
  kept. The ledger's `duplicates` column records how many were dropped.
- The robocrystallographer mineral name arrives in `condensed_structure.mineral.type`, with `.name`
  null in every row; `mineral` takes whichever is set.
- 1,964 of the 13,283 elasticity documents have `state = 'failed'`, and some "successful" ones
  report moduli of 10^13 GPa with a warning saying so. Filter on `state` and look at `warnings`.
- `energy_uncertainy_per_atom` (sic) in `thermo` is loaded as `energy_uncertainty_per_atom`.

## Updates

Wednesdays 07:40 UTC: each collection's Delta log is read (a few small GETs); a collection whose
live files (path and size) are unchanged since its last ledger row is skipped, otherwise its table is
rebuilt in a staging table, checked against the log's count and swapped in.
