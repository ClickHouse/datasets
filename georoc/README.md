# georoc — GEOROC: the geochemistry of volcanic rocks, mantle xenoliths, minerals and melt inclusions, from the literature

[GEOROC](https://georoc.eu) (Geochemistry of Rocks of the Oceans and Continents) is a compilation of
published chemical and isotopic analyses of igneous rocks, built at the Max Planck Institute for
Chemistry in Mainz since 1996 and run today by the [DIGIS](https://uni-goettingen.de/en/643472.html)
project at the University of Göttingen. Its curators read the petrology literature and transcribe
every analysis they can find - major oxides, trace elements, isotope ratios, noble gases, ages -
together with where the sample came from, what it is, and which paper reported it: about 21,000
papers.

This dataset is the whole of GEOROC as DIGIS publishes it in bulk: the **precompiled files** on
[GRO.data](https://data.goettingen-research-online.de/dataverse/digis), Göttingen's Dataverse.

| table | what |
|---|---|
| `georoc_samples` | one row per row of a precompiled file - one sample, mineral or inclusion analysis - with its location, classification, citations and the major oxides as columns |
| `georoc_values` | one row per non-empty quantity cell: every oxide, element, isotope ratio and noble gas, with its unit, as published |
| `georoc_references` | the papers, by GEOROC reference id, with DOI and year pulled out |
| `georoc_files` | the load ledger: one row per file, with GRO.data's version, id and MD5 and the loader's counts |

## Source

Twelve compilations on GRO.data, each a dataset with a DOI and versions, each a folder of CSV files:

| compilation | DOI | grouped by |
|---|---|---|
| Archaean Cratons | [10.25625/1KRR1P](https://doi.org/10.25625/1KRR1P) | craton |
| Complex Volcanic Settings | [10.25625/1VOFM5](https://doi.org/10.25625/1VOFM5) | region |
| Continental Flood Basalts | [10.25625/WSTPOX](https://doi.org/10.25625/WSTPOX) | province |
| Convergent Margins | [10.25625/PVFZCE](https://doi.org/10.25625/PVFZCE) | arc |
| Intraplate Volcanic Rocks | [10.25625/RZZ9VM](https://doi.org/10.25625/RZZ9VM) | region and era |
| Ocean Basin Flood Basalts | [10.25625/AVLFC2](https://doi.org/10.25625/AVLFC2) | province |
| Ocean Island Groups | [10.25625/WFJZKY](https://doi.org/10.25625/WFJZKY) | island group |
| Oceanic Plateaus | [10.25625/JRZIJF](https://doi.org/10.25625/JRZIJF) | plateau |
| Rift Volcanics | [10.25625/KAIVCT](https://doi.org/10.25625/KAIVCT) | rift |
| Seamounts | [10.25625/JUQK7N](https://doi.org/10.25625/JUQK7N) | province |
| Minerals | [10.25625/SGFTFN](https://doi.org/10.25625/SGFTFN) | mineral |
| Melt Inclusions | [10.25625/7JW6XU](https://doi.org/10.25625/7JW6XU) | |

Sizes, from GRO.data's metadata on 2026-11-29:

- the ten tectonic-setting compilations, release 2026-09 (version 13): 435 files, 455 MB, 534,611
  rows ([pofatu/georoc-data](https://github.com/pofatu/georoc-data)'s index of the same release);
- Minerals, release 2024-12 (version 10): 19 files, one per mineral group, 2.45 GiB - zircons
  713 MB, feldspars 471 MB, olivines 422 MB, clinopyroxenes 355 MB. At the clay-mineral file's
  density (837 rows and 7,626 values in 484 KB) that is roughly 4.5 million rows and 40 million
  values, so the minerals are most of the dataset;
- Melt Inclusions: GRO.data timed out on every request for its metadata during the session that
  wrote this loader, so its size was not measured. The loader lists it like the others.

All together, expect around 5 million rows in `georoc_samples` and 50-60 million in
`georoc_values` (an estimate from the files measured, not a count).

Two more compilations exist and are **not** loaded. *Rock Types*
([10.25625/2JETOA](https://doi.org/10.25625/2JETOA), 90 files, 358 MB) is the same rock rows
regrouped by rock type: all 912 rows of two of its files (CALC-ALKALI_BASALT, PHOSCORITE) are
rows of the tectonic-setting files by UNIQUE_ID, plutonic ones included, so loading it would
count every rock twice. *Sample Metadata* ([10.25625/4EZ7ID](https://doi.org/10.25625/4EZ7ID),
2024-12, 186 MB) is the descriptive half of the same rows.

Things about the files that shaped the loader (checked on the 2026-09 rock files and the 2024-12
mineral files):

- **Windows-1252 text with bare CR line ends**, comma-separated and quoted. One header line; the
  data; then a line `Abbreviations: ...` and a `References:` section of `"[id] text"` lines.
- **Wide.** About 190 columns: 27 descriptive ones (CITATIONS, TECTONIC SETTING, LOCATION, LATITUDE
  MIN, ... MATERIAL), then one per quantity, named with the unit in brackets (`SIO2(WT%)`,
  `LA(PPM)`, `HE3(AT/G)`) or as a ratio (`SR87_SR86`, `ND143_ND144_INI`, `EPSILON_ND`), and
  `UNIQUE_ID` last. Most cells are empty: an Australian flood basalt file is 1,298 rows and 38,128
  values, 29 a row. So the values are a long table, and the majors are also columns of
  `georoc_samples` because nearly every query wants them.
- **Every cell can cite.** `BASALT [1556]`, `s_86683 [1556]`, `WR [66] / GL [8350]`: the markers
  are GEOROC reference ids. They are stripped from the values and kept, per cell in
  `georoc_values.citations` and per row in `georoc_samples.citations`.
- **Codes.** `ROCK TYPE` VOL volcanic, PLU plutonic, PER mantle xenolith, MET, SED, PEG, VEIN, ORE;
  `MATERIAL` WR whole rock, GL volcanic glass, MIN mineral, INC inclusion, LEACH; `LAND OR SEA`
  SAE/SAQ; `ALTERATION` F/S/M/E/T. Kept as published; the file's own Abbreviations line is the key.
- **The headers are not the documented ones.** `LATITUDE MIN` rather than `LATITUDE (MIN.)`, and
  the drill depth's maximum is `DRILL DEPTHAX`. parse.py maps both spellings, and any descriptive
  column it does not know goes into `georoc_samples.attributes` (and is logged) rather than being
  dropped or mistaken for a number.
- **The mineral files are a second layout.** `CITATION` (one paper, `[84] CONRAD M. E. (1997)`)
  instead of `CITATIONS`; the bracketed spellings (`LATITUDE (MIN.)`, `DRILLING DEPTH (MIN.)`,
  `LAND/SEA (SAMPLING)` with values like `subaerial`); grain columns (`SPOT`, `CRYSTAL`,
  `RIM/CORE (MINERAL GRAINS)`, `GRAIN SIZE`, `PRIMARY/SECONDARY`), kept in `attributes`; no
  `UNIQUE_ID` (so `unique_id` is empty and a row is identified by `file`, `row`); no `MATERIAL`
  or `ROCK TYPE`; and the references follow a blank line with no heading. So the data is taken
  to end at the first line that is not a row of the header's width, and a bracket-named column
  counts as a quantity only if at least half its cells in the file are numbers (a first pass over
  the file decides) - `RIM/CORE (MINERAL GRAINS)` has brackets and is not a measurement.
- **Mineral rows are spot analyses, rock rows are samples.** A rock row is GEOROC's merged
  analysis of a sample; a mineral row is one analysis of one grain or spot, and one rock can have
  hundreds. Filter on `compilation` before counting.
- **GRO.data is slow.** On 2026-11-29 it refused connections for an hour, then served a 1.1 MB
  file in 71 seconds and timed out on half the metadata requests. Downloads are therefore cached
  by MD5 under `.state/georoc/files/`, resumed with HTTP Range, verified against GRO.data's MD5,
  and retried patiently; a run cut short is resumed by the next one.
- **The API is not a bulk route.** GEOROC 2.0's REST API needs a personal key requested by email
  and is described as being in testing; the precompiled files are the published bulk download.

## License

**CC BY-SA 4.0**, as GRO.data states on every compilation ("License/Data Use Agreement: CC BY-SA
4.0"; read from the dataset metadata, 2026-11-29). Anything derived from these tables must be shared
under the same license. Cite the compilation, e.g.

> DIGIS Team, 2026, "GEOROC Compilation: Convergent Margins", https://doi.org/10.25625/PVFZCE,
> GRO.data, V13

(`georoc_files` has the DOI and version of each), and the original papers, which every row cites.

## Loading

`populate/run.sh` reads the twelve file lists from GRO.data, downloads and parses every file two at
a time, inserts each into staging under a query id fixed per run and file, and swaps the staging
tables in only when every file of the manifest is in and the staged counts equal what the parser
read. The references are GEOROC's own complete list (https://georoc.eu/georoc/reference_list.csv,
about 21,400 entries) merged with each file's References section. An interrupted run resumes; a
run whose manifest has changed in between (a new release) starts again, but reuses every download
whose MD5 is unchanged.

`update/run.sh` runs monthly and does nothing unless a compilation's version, file list or MD5s on
GRO.data differ from `georoc_files`; DIGIS regenerates the files from the live database a few times
a year.

Environment: `GEOROC_JOBS` (files in flight, default 2), `GEOROC_DOIS` and `GEOROC_FILES` (only
these compilations or files, for smoke tests: such runs never swap), `GEOROC_ALLOW_SHRINK=1`.

## Example

```sql
-- Median whole-rock composition of volcanic rocks by tectonic setting
SELECT tectonic_setting, count() AS rocks,
       round(median(sio2), 1) AS median_sio2, round(median(mgo), 1) AS median_mgo,
       round(median(na2o + k2o), 1) AS median_alkalis
FROM georoc_samples
WHERE material = 'WR' AND rock_type = 'VOL' AND sio2 IS NOT NULL
GROUP BY tectonic_setting ORDER BY rocks DESC;
```

More in [`queries/`](queries/).
