# GNoME — the crystals Google DeepMind's graph networks discovered

In 2023 Google DeepMind's GNoME (Graph Networks for Materials Exploration) reported 2.2 million new
crystal structures, 381 thousand of them stable — an order of magnitude more stable inorganic
crystals than humanity had found before (Merchant et al., *Nature* 624, 80–85). The structures the
networks proposed were checked with DFT, and the ones that held up were published. This is that
publication: 554,054 materials as of the December 2024 update, each with its relaxed cell, its energy
and formation energy, its distance from the convex hull, its symmetry, dimensionality and band gap.

**Licence: CC BY-NC 4.0 — non-commercial.** See below.

## Tables

| Table | Rows | Description |
|---|---|---|
| `gnome` | 554,054 | one row per material: summary properties joined with the relaxed structure (lattice, species, fractional positions and the CIF itself) |
| `gnome_r2scan` | 139,541 | the materials GNoME recomputed with the r2SCAN functional |
| `gnome_hull_references` | 86,329 | the Materials Project and OQMD phases the hull was built against (54,485), and the Materials Project snapshot GNoME started from (31,844) |
| `gnome_files` | 5 | the ledger: every bucket object loaded, with its generation, size and MD5 |

About 1.3 KB a material compressed (the CIF text is most of it), so `gnome` is some 700 MiB.

Of the 554,054, 369,029 are on GNoME's own convex hull (`e_above_hull = 0`) and 544,445 lie below
the Materials Project hull (`e_above_hull_mp < 0`) — new to it. `decomposition_energy` is the
energy against the hull of all the *other* phases, negative for the ones that define the hull.

The column names are shared with [`alexandria`](../alexandria/) and [`oqmd`](../oqmd/): `formula`
(reduced, pymatgen style), `elements`, `nelements`, `nsites`, `spacegroup`, `lattice`, `species`,
`positions`, `energy_per_atom`, `formation_energy`, `e_above_hull`, `band_gap`. GNoME's DFT uses the
Materials Project settings (PBE, PAW, compatibility corrections), so its energies are comparable with
those of Alexandria and OQMD to within those corrections.

The lattice matrix is rebuilt from the CIF's six cell parameters in the pymatgen orientation (c along
z); a CIF does not carry the orientation. Every GNoME CIF is a P1 cell, so its atom list is the whole
cell — the loader checks that, and that the atom count matches the summary.

`gnome_r2scan` dates from 2023: 22,498 of its materials are no longer in the December 2024 summary,
so a join to `gnome` keeps 117,043 of them.

## Where it comes from

The public bucket `gs://gdm_materials_discovery`, read anonymously at
`https://storage.googleapis.com/gdm_materials_discovery/`:
`gnome_data/stable_materials_summary.csv`, `gnome_data/by_id.zip` (one CIF per material),
`gnome_data/stable_materials_r2scan.csv`, `external_data/external_materials_summary.csv` and
`external_data/mp_snapshot_summary.csv`.

The 2.2 million unconfirmed candidates were never released. Not loaded: `by_composition.zip` and
`by_reduced_formula.zip` (the same CIFs under other names), `legacy_versions/` (earlier snapshots of
the same files) and `auxiliary_gnome_data/` (supporting data of a different paper). The summary's
`Decomposition Energy Per Atom Relative` column is empty in every row and is left out.

## Licence

**CC BY-NC 4.0** ([`LICENSE-gnome.txt`](LICENSE-gnome.txt), the bucket's own LICENSE file, verbatim;
<https://creativecommons.org/licenses/by-nc/4.0/>). The bucket's README:

> Data contained in the Graph Networks for Materials Exploration Database is available for use under
> the terms of the Creative Commons Attribution Noncommercial 4.0 International Licence (CC BY NC 4.0).
> If you are using this resource please cite the following publication: Merchant, A., Batzner, S.,
> Schoenholz, S.S., Aykol, M., Cheon, G., Cubuk, E.D. 'Scaling Deep Learning for Materials Discovery'
> Nature (2023).

This collection redistributes the data under those terms, reshaped into tables, and grants no rights
beyond them: credit Google DeepMind and the paper, say that the data was changed, and do not use it
primarily for commercial advantage. The model code in the GNoME GitHub repository is Apache 2.0; the
data is not.

## Updates

Monthly, on the 4th at 05:50 UTC: the five objects' GCS generation, size and MD5 are compared with
the ledger, and all four tables are reloaded when any differ. The bucket has changed three times
(November 2023, September and December 2024). A full load downloads 640 MB, parses 554 thousand CIFs
in Python (about two minutes) and takes some ten minutes in all.

## Checks

`monitor/run.sh`: row counts; each table against the ledger; unique ids; most r2SCAN rows being
current materials; site arrays the length of `nsites`; the determinant of the rebuilt lattice equal to
the summary's volume; space groups 1–230; non-negative hull distances; band gaps present for most
materials; and the first row of the summary (`000006a8c4`, Cs(ZrS2)3 in C2/m) exactly as published.
