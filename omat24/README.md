# omat24 — 112 million DFT calculations on inorganic crystals (Meta Open Materials 2024)

Meta FAIR's Open Materials 2024: about 101 million density-functional-theory single-point
calculations on inorganic bulk crystals in the training split and 1 million in validation, each
with the structure, the total energy, the force on every atom and the stress on the cell. Also
the 11 million sAlex calculations, a subsample of Alexandria that Meta published with it.
Every row of every published train and validation file is loaded.

- Source: [huggingface.co/datasets/facebook/OMAT24](https://huggingface.co/datasets/facebook/OMAT24).
  It is public and not gated, but the hub only holds a README: the data itself is 24 tarballs on
  `dl.fbaipublicfiles.com/opencatalystproject/data/omat/`, which is where the loader reads them
- Paper: Barroso-Luque et al., *Open Materials 2024 (OMat24) Inorganic Materials Dataset and
  Models*, [arXiv:2410.12771](https://arxiv.org/abs/2410.12771)
- License: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/legalcode). Cite the paper above
- Size: 206.1 GB of gzip (measured with HEAD requests, 2026-11-29); about 460 bytes a row
  in ClickHouse, so roughly 50 GB for the whole table
- Updates: none expected. The training files date from 2024-10-18 and the corrected validation
  files from 2024-12-20. A monthly check fails loudly if the README starts linking tarballs the loader
  does not know

## Tables

| Table | Rows | Description |
|---|---|---|
| `omat24` | 112,850,929 | one per DFT calculation: structure, energy, forces, stress, MP2020 correction, prototype labels |
| `omat24_archives` | 24 | one per release tarball loaded, with the size it had and the rows it gave |

Row counts per split and subset:

| subset | train | val |
|---|---|---|
| rattled-1000 | 11,388,510 | 117,004 |
| rattled-1000-subsampled | 3,879,741 | 39,785 |
| rattled-500 | 6,922,197 | 71,522 |
| rattled-500-subsampled | 3,975,416 | 41,021 |
| rattled-300 | 6,319,139 | 65,235 |
| rattled-300-subsampled | 3,464,007 | 35,579 |
| aimd-from-PBE-1000-npt | 21,269,486 | 212,737 |
| aimd-from-PBE-1000-nvt | 20,256,650 | 205,165 |
| aimd-from-PBE-3000-npt | 6,076,290 | 62,130 |
| aimd-from-PBE-3000-nvt | 7,839,846 | 79,977 |
| rattled-relax | 9,433,303 | 95,206 |
| sAlex | 10,447,765 | 553,218 |

These are the README's own counts. The loader refuses to call a tarball complete unless the table
holds exactly that many rows from it, and the monitor checks all 24 again.

## What the rows are

Almost none of these structures are at equilibrium, and that is deliberate. OMat24 exists to train
machine-learned interatomic potentials, and a potential has to know what happens away from the
minimum. Starting from Alexandria structures, the generators were:

- **rattled-300/500/1000**: every atom displaced at random, Boltzmann-weighted at that temperature;
  the `-subsampled` variants are sparser samples of the same procedure
- **aimd-from-PBE-1000/3000-npt/nvt**: snapshots of ab-initio molecular dynamics at 1000 K or 3000 K
- **rattled-relax**: relaxation steps starting from rattled structures
- **sAlex**: Alexandria's own relaxation frames, subsampled (Matbench-Discovery compliant)

Energies are uncorrected VASP totals in eV (PBE or PBE+U, Materials Project compatible settings).
For most OMat24 rows the source also computed the Materials Project 2020 compatibility correction:
`energy_corrected_mp2020` is the number to compare across chemistries, and is NULL where
pymatgen could not compute one (about 3% of rows). sAlex rows carry only `sid` and
`prototype_label` in their metadata, so their task type, parent id and corrections are empty.

```sql
SELECT subset, count(), round(quantile(0.5)(arrayAvg(arrayMap(v -> L2Norm(v), forces))), 3) AS median_mean_force
FROM datasets.omat24 WHERE split = 'val' GROUP BY subset ORDER BY median_mean_force
```

In the validation files the median structure has a mean force of 0.014 eV/Å per atom in sAlex,
0.74 in AIMD at 1000 K, 1.4 at 3000 K and 3.1 in rattled-300-subsampled: the generators span the range they
were designed to.

## Things to know

- **One row is one calculation, not one material.** `parent_id` groups the calculations that
  started from the same Alexandria structure; the frames of one MD run or relaxation share `sid`
  up to the trailing step number, which is parsed into `frame`. The published frames are a
  subsample of each run, so the step numbers have gaps.
- **The cell does not move inside an MD run**, for the npt subsets as much as the nvt ones
  (measured on the validation files): the ensemble in the subset's name describes how the runs
  were generated, not anything that varies between these frames.
- **Stress** is in eV/Å³, Voigt order xx, yy, zz, yz, xz, xy, with ASE's sign convention;
  pressure in GPa is `-(stress[1] + stress[2] + stress[3]) / 3 * 160.21766`.
- `formula` and `elements` are derived from `numbers`; `composition_reduced` is the source's own.
- Dropped as carrying nothing: ASE's `calculator` ('unknown'), `calculator_parameters` (empty),
  `user`, `ctime` and `mtime`. Every other key of every row is a column; the loader fails on a
  key it does not know rather than dropping it.

## Not loaded

- The "1M" subsplit (`omat24_1M_251210.tar.gz`): a random sample of these same rows, published as
  a convenience for model development.
- The validation files of 2024-10-18, which contained duplicated structures and were replaced on
  2024-12-20 ([fairchem#942](https://github.com/FAIR-Chem/fairchem/issues/942)). Only the
  corrected files are here.

## How it is loaded

Each tarball is gzip of a tar of ASE LMDB files (`*.aselmdb`, 30-120 MB each). An `.aselmdb` is an
LMDB database whose values are **zlib-compressed JSON** of an ASE DB row — not pickle, and no
numpy encoding in any file read so far — so nothing of the fairchem or ASE stack is needed: the
Python `lmdb` module opens the file, `zlib` unpacks the value, and ClickHouse parses the JSON.

Each tarball is first downloaded to local disk with byte-range resume (the largest is 34 GB, two
at a time), because the CDN breaks off long transfers every few minutes and a gzip stream cannot be
entered in the middle: reading straight off the network, as the first version did, lost five
tarballs in half an hour on the first production run. `stream.py` then reads the local tarball,
copies one LMDB file at a time to the working directory (LMDB needs random access), and writes
batches of about 2 GB that a background thread hands to `insert-batch.sh`; each batch goes through
its own staging table and is checked against the rows the stream sent before it is moved in. What
is already loaded is decided from `omat24` itself, by file, so a rerun after any failure carries on
where it stopped and never loads a file twice. The tarball is deleted once it is recorded complete.

Expected full load: download-bound, two tarballs at a time at the ~50 MB/s one connection to
`dl.fbaipublicfiles.com` gets, so about an hour of transfer and two to four hours in all.

```
lib/run.sh omat24 populate                                  # everything, OMAT24_JOBS=2 at a time
OMAT24_ONLY=rattled-relax OMAT24_SPLIT_ONLY=val lib/run.sh omat24 populate   # one tarball
```
