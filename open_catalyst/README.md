# open_catalyst — every labelled DFT frame of OC20, OC22 and ODAC23

The Open Catalyst Project's three DFT datasets: **OC20** (adsorbates on intermetallic and other
catalyst surfaces), **OC22** (oxide electrocatalyst surfaces) and **ODAC23** (CO2 and water in
metal-organic frameworks, for direct air capture). Every structure for which VASP computed an
energy and the force on every atom and whose labels are published is a row: each step of each
relaxation, each MD snapshot, each rattled structure, in the train and validation splits.

- Source: Meta FAIR, documented at [fair-chem.github.io](https://fair-chem.github.io) (catalysts →
  OC20, OC22; DAC → ODAC23); files on `dl.fbaipublicfiles.com`, no account or token
- Papers: Chanussot et al., *ACS Catalysis* 2021 ([10.1021/acscatal.0c04525](https://doi.org/10.1021/acscatal.0c04525));
  Tran et al., *ACS Catalysis* 2023 ([10.1021/acscatal.2c05426](https://doi.org/10.1021/acscatal.2c05426));
  Sriram et al., [arXiv:2311.00341](https://arxiv.org/abs/2311.00341)
- Licence: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode), all three. Cite the papers above
- Size: 16 archives, 774 GB compressed, about 3.6 TB of text (sizes measured with HEAD
  requests 2026-11-29; uncompressed sizes from the docs). An estimated 400 million frames;
  2.3 KB a frame in ClickHouse (measured on s2ef_val_id), so roughly 1 TB
- Updates: none expected. These are finished releases (2021, 2022, 2023-24; ODAC23 is formally
  superseded by ODAC25). A monthly check fails loudly if any archive changes on the server

## Tables

| Table | Rows | Description |
|---|---|---|
| `open_catalyst_frames` | ~400 M (est.) | one per DFT frame: atoms, positions, forces, cell, energies, tags, fixed atoms |
| `open_catalyst_systems` | 1,343,372 | one per OC20/OC22 system: bulk, surface, adsorbate, site, anomaly flag, reference energy |
| `open_catalyst_oc22_splits` | 106,660 | OC22's official train/val_id/val_ood lists for the IS2RE and S2EF tasks, one row per trajectory and list |
| `open_catalyst_archives` | 16 | one per release archive loaded, with its size, member and frame counts and its README |

## The archives, and how they overlap

| project | source | compressed | what it holds |
|---|---|---|---|
| OC20 | `s2ef_train_all` | 241 GB | S2EF training frames, 133,934,018 |
| OC20 | `s2ef_val_id`, `_ood_ads`, `_ood_cat`, `_ood_both` | 7.3 GB | S2EF validation frames, ~1 M each |
| OC20 | `s2ef_rattled` | 30.6 GB | rattled structures (S2EF extra) |
| OC20 | `s2ef_md` | 45.0 GB | short ab-initio MD from relaxed states (S2EF extra) |
| OC20 | `is2res_train_trajectories` | 116.8 GB | every frame of ~466k IS2RE/IS2RS training relaxations |
| OC20 | `is2res_val_*_trajectories` | 23.5 GB | the same for the four validation splits, ~25k each |
| OC20 | `slab_trajectories` | 20.5 GB | relaxations of the ~294k bare catalyst surfaces |
| OC22 | `oc22_trajectories` | 36.2 GB | every frame of the S2EF-Total and IS2RE-Total relaxations (ASE .traj) |
| ODAC23 | `odac23_extxyz_train`, `_val` | 253.6 GB | every frame of the MOF + guest relaxations |

**An OC20 S2EF frame is a copy of a trajectory frame.** The S2EF sets were sampled from
relaxations; where a system is in both, the same `(system_id, frame)` has identical energy,
positions and forces in both sources (checked on the validation sets). But neither contains the
other: the S2EF validation set `val_id` covers 68,460 systems, of which only ~25,000 have a
released trajectory, and the trajectories hold the frames the sample skipped. **Count within
one `source`**, or deduplicate on `(system_id, frame)` across them.

## Energies

- **OC20** files give the raw VASP total energy. The adsorption energy — what catalyst screening
  is about — is `energy - reference_energy`, where the reference is the clean slab plus gas-phase
  references. S2EF frames carry it per frame; for trajectory frames take it from
  `open_catalyst_systems.reference_energy` (the two agree exactly wherever both exist).
- **OC22** gives total energies (OC22 models are trained on totals, not adsorption energies).
- **ODAC23** files' `energy` is already referenced (an adsorption energy, typically tenths of an
  eV); the raw total is in `total_energy` (the files' `raw_y`). `total_energy` holds the DFT total
  for all three projects, so it is the column to compare like with like.

```sql
SELECT s.ads_symbols, count(), round(quantile(0.5)(t.e - s.reference_energy), 2) AS median_adsorption_ev
FROM (SELECT system_id, argMax(energy, frame) AS e FROM datasets.open_catalyst_frames
      WHERE source LIKE 'is2res_val_%' GROUP BY system_id) AS t
JOIN datasets.open_catalyst_systems AS s ON s.project = 'OC20' AND s.system_id = t.system_id
WHERE s.anomaly = 0 GROUP BY 1 ORDER BY 3
```

## Things to know

- `tags`: OC20 0 subsurface, 1 surface, 2 adsorbate; ODAC23 0 framework, 1 CO2, 2 H2O (as observed).
  `move_mask` (OC20 only) is false for the fixed subsurface atoms, whose forces never relax to zero.
- `frame` is the step along the relaxation: from the S2EF `.txt` (`frame<k>`) for S2EF rows, the
  order in the file for OC20 and OC22 trajectories, the files' `fid` for ODAC23.
- `system_id`: OC20 `random<n>`; OC22 the `traj_id` from the file name, which is also what
  `open_catalyst_systems.system_id` uses (its integer `sid` is kept alongside); ODAC23 the `sid`.
- OC22 trajectories carry no fixed-atom mask or tags. Their VASP settings (`INCAR`-like
  parameters, ~3 KB) are in `info['calculator_parameters']` on the first frame and wherever they
  change, rather than repeated on every frame.
- `open_catalyst_systems.anomaly`: about a quarter of OC20 systems are flagged (adsorbate
  dissociated, desorbed, surface reconstructed, or the misplaced CHCOH); every `*CH*COH` system is.
  Most adsorption-energy work excludes them.
- Numbers are copied from the text into ClickHouse without passing through a float, so values
  are exactly what the files say (8 decimals for OC20; ODAC23 cells are float32-noisy at source).

## Not loaded

- **Test splits.** OC20 withholds their labels (they are scored on the leaderboard). OC22's and
  ODAC23's exist only as LMDBs of pickled PyTorch Geometric `Data` objects; reading them would mean
  installing torch and unpickling files that can name arbitrary code.
- **The precomputed LMDBs** (`is2res_train_val_test_lmdbs`, `s2ef_test_lmdbs`, OC22's
  `s2ef_total_train_val_test_lmdbs`, `odac23_s2ef`, `odac23_is2r`): the same pickled format, and
  for train and validation the same frames as the archives loaded here.
- **The S2EF 200K/2M/20M subsets** and the **per-adsorbate trajectory tarballs**: subsets and
  re-groupings of rows already here.
- **Bader charges** (`oc20_bader_data.tar`) and ODAC23 **DDEC charges**: raw analysis outputs,
  not frames; candidates for a later table.
- ODAC25, OC20-Dense, OC20NEB, OC25: later, separate releases.

## How it is loaded

Each archive is a tar (or a gzip of one — two of the OC20 extras are gzip despite their `.tar`
names) of many small files. `stream.py` reads it straight off the download, parses members in
`OC_PROCS` worker processes (extended XYZ for OC20 and ODAC23; ASE's binary ULM trajectory format
for OC22, read with a 40-line parser rather than ASE), and hands ~2 GB batches to
`insert-batch.sh`, each through its own staging table and checked against the frame count the
stream sent. What is loaded is decided from `open_catalyst_frames` itself (distinct `member` per
`source`), so a rerun carries on and never loads a member twice. A plain tar is resumed with an
HTTP range request from the last loaded member's tar header (`archive_offset`); a gzip one is
streamed again from the start with loaded members skipped as they pass.

Expected full load: s2ef_val_id (1 M frames, 1.8 GB) took 90 seconds with four workers, about
11,000 frames a second per archive; with two archives at a time, about a day in all, the 241 GB
`s2ef_train_all` (~3.5 hours) and the 248 GB ODAC23 train archive being the long poles.

```
lib/run.sh open_catalyst populate                           # everything, OC_JOBS=2 archives at a time
OC_ONLY=s2ef_val_id lib/run.sh open_catalyst populate       # one archive
OC_ONLY=systems lib/run.sh open_catalyst populate           # only the mapping table
```
