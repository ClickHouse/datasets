# AlphaFold DB — a predicted 3D structure for nearly every known protein

The AlphaFold Protein Structure Database holds Google DeepMind's AlphaFold predictions of the 3D
structure of almost every protein in UniProt — 241 million of them in version 6 (2025) — plus
community sets added since: AllTheBacteria genomes (ATBC), viral proteins (BFVD, VR3D) and
Trypanosoma (NTDX). This table is one row per model: which protein, which organism, the modelled
sequence, and how confident the prediction is.

The confidence is the point. AlphaFold's pLDDT, 0-100 per residue, says how much to trust each
part of the structure; above 90 it is about as good as an experimental structure, below 50 the
region is usually disordered rather than mispredicted. `mean_plddt` averages it over the model, and
the three `fraction_plddt_*` columns give the share of residues in each band.

## Tables

| Table | Rows | Description |
|---|---|---|
| `alphafold_models` | ~250 M | one row per predicted structure |
| `alphafold_snapshots` | one per file and load | which provider metadata files the table was loaded from |

The structure files themselves are at
`https://alphafold.ebi.ac.uk/files/<model_id>-model_v6.cif` (and `.pdb`, plus the
`-predicted_aligned_error_v6.json`). UniProt models join to [`uniprot`](../uniprot/) on
`uniprot_accession = accession`.

## Where it comes from

The per-provider metadata CSVs at
[ftp.ebi.ac.uk/pub/databases/alphafold/release/metadata/](https://ftp.ebi.ac.uk/pub/databases/alphafold/release/metadata/),
read with `url()` — `gdm_2025_09.csv` alone is 95 GB, because each row carries the sequence. The
listing is read on every load, so a new provider is picked up without a code change. The GCS
bucket and the BigQuery table are older (v4, 214 M models) and not used.

## License

[CC BY 4.0](https://alphafold.ebi.ac.uk/faq). Cite Jumper et al., *Highly accurate protein
structure prediction with AlphaFold*, Nature 2021, and Varadi et al., *AlphaFold Protein Structure
Database*, Nucleic Acids Research 2024.

## Updates

Weekly, Tuesday 04:00 UTC: a listing and one HEAD per file; the table is rebuilt when any file has
changed. ftp.ebi.ac.uk serves about 1 MB/s per connection to this host, so a rebuild takes most
of a day.
