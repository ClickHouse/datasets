# NCBI Virus — every viral sequence in GenBank and RefSeq, with the bases

All 15.2 million viral nucleotide sequences that GenBank and RefSeq hold — 294 billion bases —
each with what NCBI Virus knows about it: the ICTV family, genus and species, the genome type,
whether it is complete, the host it came from, where and when it was collected, who submitted it,
and the SRA runs it was assembled from. And the sequence itself, so that you can search it.

SARS-CoV-2 is 9.2 million of the rows, influenza A 1.7 million, HIV-1 1.4 million; the rest is
83,000 other species from bacteriophages to giant viruses. The 19,600 RefSeq records are the
curated reference genomes, about one per species.

## Where it comes from

[NCBI Virus](https://www.ncbi.nlm.nih.gov/labs/virus/) publishes its whole collection as two bulk
files, rebuilt about daily:

- [`AllNuclMetadata.csv.zst`](https://ftp.ncbi.nlm.nih.gov/genomes/Viruses/AllNuclMetadata/) —
  one row per sequence, 23 columns, about 200 MB;
- [`AllNucleotide.fa.zst`](https://ftp.ncbi.nlm.nih.gov/genomes/Viruses/AllNucleotide/) — every
  sequence as FASTA, 6.2 GB compressed and 279 GiB uncompressed.

We stream the FASTA through a small C converter (`lib/bio/fasta2tsv.c`, which keeps up with
`zstd`), join it to the metadata on the accession in `clickhouse-local`, and replace the table.

The two files are refreshed on different days, so the FASTA usually has a few thousand sequences
released after the metadata file was written. Those rows are kept, with empty metadata columns
(`sequence_type = ''`) until the next reload; the monitor checks that they stay under 1%.

A handful of sequences in NCBI's bulk FASTA differ from the record they belong to: 77 of
15.2 million on 2026-11-27, where `length` (from the metadata) and `length(sequence)` disagree.
OQ352141.1, for instance, is 183,466 bp at NCBI and 6,942 bp in `AllNucleotide.fa`. They are kept
as published; filter on `length = length(sequence)` if it matters.

## Licence

Public domain in the US as a work of the US government. NCBI's policy: *"NCBI itself places no
restrictions on the use or distribution of the data contained therein. Nor do we accept data when
the submitter has requested restrictions on reuse or redistribution."* Submitters may hold
patents on some sequences; see the
[NCBI policies](https://www.ncbi.nlm.nih.gov/home/about/policies/).

## Tables

| Table | Rows | Description |
|---|---|---|
| `ncbi_virus` | ~15.2 M | one row per sequence record, metadata and bases |
| `ncbi_virus_snapshots` | one per load | which publication of the two files each reload came from |

`ncbi_virus` is sorted by `(family, genus, species, accession)`, which puts near-identical
genomes next to each other: the 294 Gbases compress about seventeen-fold with ZSTD(3). Filter on
`family` (and then `genus`, `species`) wherever you can; an accession lookup without the family
reads the whole `accession` column, which is fine, while a sequence scan without it reads every
base.

`sequence_md5` is the MD5 of the upper-cased sequence. Identical genomes share it — see
`queries/04` — and it is the same convention UniParc and RNAcentral use for their checksums.

## Searching sequences

There is no index on the bases; a search is a scan, and a column store makes a scan cheap when
it is narrowed by the sort key. `position(sequence, 'ACGT...')` finds an exact motif
(`queries/03`); a regular expression with `match()` finds a degenerate one; and
`queries/06` identifies an unknown fragment the way BLAST's first stage does — by counting how
many of its overlapping 20-mers each reference genome contains.

## Updates

Weekly, Saturday 03:00 UTC: two HEAD requests, and a full reload when either file has changed.
Records are revised and suppressed between releases, so the table is replaced rather than
appended to.
