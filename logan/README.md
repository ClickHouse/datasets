# Logan — assembly statistics for every run in the Sequence Read Archive

Logan assembled the entire public Sequence Read Archive. Every run as of the freeze — tens of
millions of them, over fifty petabases of reads — was turned into unitigs and contigs on AWS in
about a month, and the assemblies were published in `s3://logan-pub`. This table is the per-run
summary: how many contigs and unitigs each run assembled into, their total length, N50 and
longest sequence, and how large the files are.

It joins to [`sra_runs`](../sra/) on `accession = acc`, which is where the organism, study,
instrument and sample metadata live. Together they answer questions about the archive that the
reads themselves are too big to answer: which assays assemble well, how much distinct sequence a
petabase of reads really contains, and where in the archive the long contigs are.

- Source: [`s3://logan-pub/stats/logan-seqstats-contigs-v1.2.parquet`](https://logan-pub.s3.amazonaws.com/stats/logan-seqstats-contigs-v1.2.parquet)
  (2.0 GB), from the Logan project at Institut Pasteur — see
  [github.com/IndexThePlanet/Logan](https://github.com/IndexThePlanet/Logan) and Chikhi et al.,
  *Logan: planetary-scale genome assembly surveys life's diversity*, bioRxiv 2024,
  doi:10.1101/2024.07.30.605881.
- License: the AWS Open Data registry entry for Logan gives *"NCBI Policy and NIH Genomic Data
  Sharing Policy"* — the terms of the public SRA data it was assembled from. The project's
  repository has no license file of its own.

## Tables

| Table | Rows | Description |
|---|---|---|
| `logan_assemblies` | 38,124,741 | one row per SRA run Logan v1.2 assembled |
| `logan_versions` | one per release | which Logan release the table holds |

701,117 runs have no contig statistics (an empty or failed assembly); their `contigs` is 0.

**Not loaded:** the assemblies themselves (petabytes; each is a public `.fa.zst` object, and
`queries/03` builds its URL), and Logan's `sra_taxid.csv.zst`, which maps each run's organism
*name* to every NCBI taxid with that name — 91 million rows for 37 million runs — so that choosing
one would be inventing data. Join to `sra_runs` for the organism, and to `ncbi_taxonomy` for
taxonomy.

## Updates

Logan is released in frozen versions (v1.1 for SRA as of December 2023, v1.2 for 2025). The update
checks monthly for a newer `logan-seqstats-contigs-v*.parquet` and replaces the table when one
appears.
