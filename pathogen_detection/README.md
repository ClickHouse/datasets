# NCBI Pathogen Detection — 3 million sequenced pathogen isolates and their resistance genes

NCBI Pathogen Detection collects the genomes that public-health laboratories sequence to track
foodborne, hospital-acquired and environmental pathogens — Salmonella, E. coli and Shigella,
Campylobacter, Listeria, Klebsiella, Acinetobacter, Candida auris and about a hundred more groups
— and runs every one through the same pipeline: assembly, SNP clustering to find isolates close
enough to share a source, and AMRFinderPlus to list the antimicrobial-resistance, stress and
virulence genes in each genome. It is how outbreaks are linked across states and countries.

## Tables

| Table | Rows | Description |
|---|---|---|
| `pathogen_isolates` | ~3 M | one row per isolate: where, when and from what it was collected; its AST results and AMR, stress and virulence genotypes |
| `pathogen_clusters` | millions | isolate to SNP cluster: genomes within a few SNPs of each other |
| `pathogen_snapshots` | one per group and load | which build of each organism group a load came from |

`amr_genotypes`, `stress_genotypes` and `virulence_genotypes` are arrays of gene symbols, with
`=PARTIAL`, `=MISTRANSLATION`, `=POINT` and so on when a hit is not a complete gene.
`ast_phenotypes` holds laboratory susceptibility results as `drug=R/I/S`. `min_same` and `min_diff`
are the SNP distances to the closest clinical and environmental isolates.

## Where it comes from

The latest build of every organism group at
[ftp.ncbi.nlm.nih.gov/pathogen/Results](https://ftp.ncbi.nlm.nih.gov/pathogen/Results/):
`<group>/latest_snps/AMR/*.amr.metadata.tsv` and `Clusters/*.reference_target.cluster_list.tsv`,
read positionally after a header check, with each file's line count checked against the rows
loaded. Not loaded: the pairwise SNP distances within clusters (27 GB of Parquet for Salmonella
alone), the SNP trees, and MicroBIGG-E's per-gene hit table (BigQuery only).

## License

Public domain (NCBI places no restrictions on the use or distribution of the data).

## Updates

Twice weekly, Monday and Thursday: every group's latest build, both tables replaced.
