# Alexandria — 6.8 million DFT-relaxed crystals, under three functionals

Alexandria is the open materials database of Jonathan Schmidt, Miguel Marques and colleagues
(Ruhr-Universität Bochum): inorganic crystals relaxed with density-functional theory, each with its
energy, its distance from the convex hull of stability, its band gap and magnetisation, and the full
relaxed cell — lattice, atoms, and the residual forces and stresses. Most of it was proposed by
machine-learning models and then confirmed by DFT; it is one of the largest collections of computed
crystals in the world, and the training set of many universal interatomic potentials.

PBE covers bulk (3D) crystals, single layers (2D) and chains (1D). The PBEsol and SCAN sets
recompute some 415 thousand of the PBE crystals with two better functionals, under the same
`material_id`, so the same crystal can be compared under three approximations.

## Tables

| Table | Rows | Description |
|---|---|---|
| `alexandria` | 6,759,880 | one row per entry per functional: composition, symmetry, lattice, sites, energies, hull distance, band gaps, magnetisation, forces, stress |
| `alexandria_files` | 71 | the ledger: every source file, its size and date, and the rows it gave |

Rows per set, counted from the source files on 2026-11-29:

| functional | dimensionality | entries | files |
|---|---|---|---|
| PBE | 3 | 5,777,914 | 58 (release 2025.07.02) |
| PBE | 2 | 137,833 | 2 |
| PBE | 1 | 13,295 | 1 |
| PBEsol | 3 | 415,419 | 5 |
| SCAN | 3 | 415,419 | 5 |

About 545 bytes a row compressed in ClickHouse (measured on 160 thousand rows), so some 3.5 GiB in all.

The column names are shared with [`gnome`](../gnome/) and [`oqmd`](../oqmd/): `formula`, `elements`,
`nelements`, `nsites`, `spacegroup`, `lattice` (3x3, angstrom, rows are the lattice vectors),
`species` and `positions` (fractional), `energy_per_atom`, `formation_energy` and `e_above_hull`
(eV/atom), `band_gap` (eV). Two things to know when comparing:

- `band_gap` is the fundamental (indirect) gap; `band_gap_direct` is the direct one.
- `e_above_hull` is measured against this database's own hull for that functional. 0 means on the
  hull; `e_phase_separation` is negative for the phases that define it.

## Where it comes from

The "complete database" downloads at
[alexandria.icams.rub.de/datasets.html](https://alexandria.icams.rub.de/datasets.html):
bzip2'd JSON under `https://alexandria.icams.rub.de/data/{pbe/<release>,pbe_2d,pbe_1d,pbesol,scan}/`,
each file one object holding a list of pymatgen `ComputedStructureEntry` records (100,000 per file).
The newest dated directory under `data/pbe/` is the current PBE release; older ones are not loaded.
PBEsol and SCAN were computed from an older PBE release: 6,446 of their 415,419 ids (the same ones
in both) are no longer in the current PBE set, so a join to PBE loses 1.55% of them. One 2D entry
(a Rb monolayer in `alexandria_2d_000`) has an empty `material_id` in the source; it is kept.

Not loaded: the geometry-optimisation trajectories (`data/geo_opt_paths/`, 136 GB of bzip2 — every
ionic step of every relaxation, a separate machine-learning training set), the convex-hull-only
files (a subset of these entries), the phonon sets, the benchmarks and the older one-off datasets.

## Licence

[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), per the site's About page. Credit
Alexandria and cite Schmidt et al., *Sci. Adv.* 7, eabi7948 (2021), *Adv. Mater.* 35, 2210788 (2023)
and Cavignac et al., *J. Phys. Mater.* 9, 025014 (2026).

## Updates

Monthly, on the 3rd at 05:40 UTC: the five directories are listed and compared with the ledger
(name, size, modification time). When anything differs — a new PBE release, a corrected file — both
tables are rebuilt in staging and swapped in whole. A full load reads about 4 GB from the site and
takes around an hour; each file is parsed whole in clickhouse-local (about 20 s and 2.6 GB of memory
for 100,000 entries).

## Checks

`monitor/run.sh`: the row count, the ledger against the table file by file, uniqueness of
`(functional, material_id)`, all five sets present, site arrays the length of `nsites`, 3x3 lattices
with positive volume, hull distances non-negative, PBEsol/SCAN ids being PBE ids, and diamond silicon
(`agm003157600`) with its PBE gap of 0.65 eV.
