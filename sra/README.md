# Sequence Read Archive — what the world has sequenced

The Sequence Read Archive is where raw DNA sequencing data goes: every genome, transcriptome,
metagenome and amplicon study that a journal asked to be deposited, from NCBI, EBI and DDBJ
together — over 45 million public runs and tens of petabases. The reads themselves are far too big
for a table. This is the metadata: what each run sequenced, on which instrument, with what
library, from which sample, collected where and when, in which study — and, separately, the
ledger of every object the archive has ever issued, including what was withdrawn and what sits
behind controlled access.

## Tables

| Table | Rows | Description |
|---|---|---|
| `sra_runs` | ~45.6 M | one row per public run, with experiment, sample and study metadata |
| `sra_accessions` | hundreds of millions | every SRA accession of every type and status |
| `sra_snapshots` | one per load | which publication of each source a load came from |

`sra_runs` is NCBI's own denormalised metadata table — the one it publishes for Athena and
BigQuery — with the column names kept, so queries written against `sra.metadata` port over. The
BioSample attributes, free-form key/value pairs that differ from study to study, are a `Map`:
`attributes['host_sam']`, `attributes['env_biome_sam']` and so on (`queries/05`). The raw JSON
copy of the same attributes (`jattr`) is not kept.

`sra_accessions` is `SRA_Accessions.tab`: submissions, studies, samples, experiments, runs and
analyses with their status (live, suppressed, withdrawn, unpublished), visibility (public or
controlled access), dates, sizes, BioSample and BioProject, and what replaced what. Missing values,
written `-` in the source, are empty strings or NULL.

Assembly statistics for every run — Logan's contig N50s and lengths — are in [`logan`](../logan/),
joined on `logan_assemblies.accession = sra_runs.acc`.

## Where it comes from

- `sra_runs`: [`s3://sra-pub-metadata-us-east-1/sra/metadata/`](https://registry.opendata.aws/ncbi-sra/),
  about 30 Parquet objects (14 GB) that NCBI rewrites every day around 04:00 UTC. Read with `s3()`
  directly; the row count read from the Parquet footers is checked against the load.
- `sra_accessions`: [`SRA_Accessions.tab`](https://ftp.ncbi.nlm.nih.gov/sra/reports/Metadata/),
  33 GB of TSV rebuilt daily. Streamed into the table, never stored; the bytes received are
  checked against the Content-Length.

## Licence

Public domain in the US as a work of the US government. NCBI's policy: *"NCBI itself places no
restrictions on the use or distribution of the data contained therein."* Controlled-access
*data* (dbGaP) is not here — only the public record that it exists.

## Updates

Daily at 10:00 UTC for `sra_runs`, when NCBI has rewritten the Parquet. `sra_accessions` weekly.
Both tables are replaced rather than appended to, since runs are suppressed and studies
re-released between publications.
