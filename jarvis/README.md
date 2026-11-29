# JARVIS — NIST's materials databases: 95,000 DFT materials and what they do

JARVIS (Joint Automated Repository for Various Integrated Simulations) is the materials-design
infrastructure of the US National Institute of Standards and Technology. Its core, JARVIS-DFT, is
95,005 bulk and monolayer materials computed with density-functional theory and characterised far
beyond a band gap: two functionals' gaps (OptB88vdW and the more accurate TBmBJ), elastic tensors,
dielectric and piezoelectric response, infrared modes, effective masses, Seebeck coefficients,
topological spillage, solar-cell efficiency and electron-phonon superconductivity. Around it sit
smaller databases built on the same materials — force-field benchmarks, superconductors,
vacancies, surfaces and interfaces — and a training set of 829,576 Quantum ESPRESSO calculations.

- Source: the JARVIS datasets on figshare ([Kamal Choudhary's figshare](https://figshare.com/authors/Kamal_Choudhary/4445539)),
  through the same `https://ndownloader.figshare.com/files/<id>` links
  [jarvis-tools](https://github.com/usnistgov/jarvis) uses (`jarvis.db.figshare`)
- Licence: CC BY 4.0, every dataset ([`LICENSE-jarvis.txt`](LICENSE-jarvis.txt)); cite Choudhary et
  al., npj Comput. Mater. 6, 173 (2020)
- Updates: monthly check of each dataset's figshare article; a table is rebuilt when a new release
  appears (dft_3d had releases in 2021-08, 2022-12 and 2025-09)

## Tables

| Table | Rows | Description |
|---|---|---|
| `jarvis_dft` | 95,005 | JARVIS-DFT: dft_3d (93,902, release 2025-09-24) and dft_2d (1,103, 2022-12-12): structure and every computed property |
| `jarvis_ff` | 2,538 | JARVIS-FF: elastic constants, vacancy and surface energies of crystals relaxed with 108 classical interatomic potentials |
| `jarvis_supercon` | 1,219 | electron-phonon superconductivity: Tc, λ, ω_log and the Eliashberg function α²F, for 1,058 bulk and 161 2D materials |
| `jarvis_vacancies` | 464 | vacancy formation energies, with the bulk and defective supercells |
| `jarvis_surfaces` | 607 | slabs: surface energy, work function, band edges, electrostatic potential profile |
| `jarvis_interfaces` | 593 | film/substrate heterostructures: band gap and band offset |
| `jarvis_qe_tb` | 829,576 | the JARVIS-QETB training set: Quantum ESPRESSO energies, forces and stresses of distorted unary and binary structures |
| `jarvis_releases` | | the load ledger: which figshare file each dataset came from, its checksum and record count |

`jid` (`JVASP-1002` is silicon) joins `jarvis_dft` to the supercon, vacancy, surface and interface
tables; `reference` in `jarvis_dft` and `jarvis_ff` is the Materials Project id of the starting
structure (`mp-149`), which joins the [`materials_project`](../materials_project/) tables on
`legacy_material_id`. About 400 MB of zips; a full load takes minutes.

## Source defects, and what was done about them

- **Bare `NaN` and `Infinity` in the JSON.** The files are written by Python, which emits them as
  bare tokens; they are not JSON, and ClickHouse's JSON functions return defaults for the whole
  document rather than fail — 179 dft_3d records came out with no jid, formula or structure. They
  are turned into `null` before parsing. In `qe_tb`, a pandas round trip had already turned two
  formulas into floats: sodium nitride `"NaN"` became `NaN` and indium fluoride `"InF"` became
  `Infinity` (210 records); those two are put back as the strings they were.
- **`ehull` in the 2025-09-24 dft_3d release is unusable.** Its median is 1.74 eV/atom and two thirds
  of the materials sit more than 1 eV above the hull; MgB2 (JVASP-1151) is at 2.40, where the
  2022-12-12 release had it at 0. A few new entries with implausible energies (a MoN with a
  formation energy of +1.9 eV/atom marked on the hull) appear to have become the hull. The column
  is loaded as published; use `formation_energy_peratom` or the [`materials_project`](../materials_project/)
  hull instead until JARVIS fixes it.
- **`kv` in JARVIS-FF is the shear modulus.** In `jff-7-24-2021` the top-level `kv` is a copy of
  `gv` (Pb: both 5.794 GPa; the tensor's Voigt bulk modulus is 39.16). `bulk_modulus_kv` and
  `shear_modulus_gv` here come from the elastic tensor data instead.
- `nat` in dft_3d/dft_2d is half the number of sites stored for 1,820 materials (mostly monolayers,
  whose stored cell is doubled); `site_elements` is the stored structure.
- 154 interfaces appear twice under one name, as two calculations with different energies; both
  are kept, told apart by `record_index` (the position in the source file).
- The `qe_tb` dataset does not state its units, and they are not those of JARVIS-DFT
  (`final_energy` is not `natoms × energy_per_atom`); values are as published.

## What was left out

- `cfid_3d` and the `desc`/`cfid` columns: Classical Force-field Inspired Descriptors, a
  1,557-number ML feature vector derived from each structure, not a measurement.
- Datasets jarvis-tools mirrors from other projects (Materials Project, OQMD, AFLOW, QM9, COD,
  Alexandria, OCP, C2DB, hMOF, ...): not NIST's to license; several are loaded in their own right.
- `alignn_ff_db` and `m3gnet_mpf` (ML force-field training sets), the Raman database (computed on
  MP structures by another group), `edos_pdos` (interpolated densities of states), `supercon_chem`
  and `mag2d_chem` (chemical-formula lists): candidates for a second pass.
- The raw calculation archives each dft row links to (`raw_files`: VASP inputs and outputs per
  material, thousands of zips) and the per-material XML pages (`xml_url`).

## Updates

The 3rd of each month, 08:15 UTC: each dataset's figshare article is asked for its newest file
(nine small API calls). A table whose files are all unchanged is skipped; otherwise it is rebuilt
in a staging table, its row count held to the files' record counts, and swapped in.
