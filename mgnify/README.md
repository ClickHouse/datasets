# MGnify proteins — 5.7 billion proteins from environmental and microbiome DNA

MGnify, EMBL-EBI's metagenomics resource, assembles the DNA sequenced from soil, seawater,
sediments, human and animal guts and every other microbial community deposited in the public
archives, predicts the proteins encoded in it, and clusters them. The resulting protein database
is the largest catalogue of protein sequences there is: 5.7 billion proteins, most from organisms
never cultured — the same proteins whose structures the ESM Metagenomic Atlas predicted.

## Tables

One table per Parquet table of the release, prefixed `mgnify_`: `mgnify_protein_sequences`
(every protein and its sequence), `mgnify_proteins_metadata` and `mgnify_clusters_metadata` (where
each protein was found: study, assembly, contig, coordinates), `mgnify_clusters` and
`mgnify_cluster_seqs` (clustering at 50% identity), `mgnify_biomes` and `mgnify_biome_counts`
(the environments each protein occurs in), `mgnify_counts`, and `mgnify_proteins_pfam` (Pfam domain
hits). `mgnify_files` is the ledger. `protein_id` is the number in an MGYP accession:
`MGYP000000077819` is `protein_id = 77819`, which is how these tables join to
[`esm_atlas`](../esm_atlas/).

## Where it comes from

The current release at
[ftp.ebi.ac.uk/pub/databases/metagenomics/peptide_database/current_release](https://ftp.ebi.ac.uk/pub/databases/metagenomics/peptide_database/current_release/),
~1.8 TB of Parquet, each table checked against its Parquet row count. The TSV and FASTA files of
the release hold the same data. ftp.ebi.ac.uk is slow from the loading host (~1 MB/s per
connection), so the load takes days.

## Licence

CC0 1.0 (the release's LICENSE). Cite Richardson et al., *MGnify: the microbiome sequence data
analysis resource in 2023*, Nucleic Acids Research.

## Updates

New releases are loaded by hand (regenerate the definitions, run populate).
