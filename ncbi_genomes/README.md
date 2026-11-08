# NCBI genomes — every assembly NCBI holds, who submitted it and how good it is

Every genome assembly NCBI holds — what it is, who submitted it, how good it is, and whether it is
filed under the right name. Six tables covering the whole archive: both of NCBI's collections,
current and withdrawn, with the quality and contamination reports and the taxonomy to join them to.

This is the catalogue, not the sequences. NCBI's actual FASTA lives under `genomes/all/` and runs to
hundreds of terabytes in one directory per assembly; nothing here touches it. What is here is the
part you cannot get by downloading one genome at a time — the shape of the whole archive, which is
the only way to ask how complete public genomics actually is, or how much of it is wrong.

- Source: <https://ftp.ncbi.nlm.nih.gov/genomes/ASSEMBLY_REPORTS/> and
  <https://ftp.ncbi.nlm.nih.gov/pub/taxonomy/new_taxdump/>
- Coverage: the complete archive, from the first assemblies of the late 1990s to yesterday
- Updates: daily, a few hours after NCBI's own nightly rebuild
- License: public domain. NCBI's databases are US Government work and carry no copyright; see
  [NCBI's policy](https://www.ncbi.nlm.nih.gov/home/about/policies/). Individual submitters'
  sequence records can carry their own terms, which is a question for `genomes/all/` and not for
  this catalogue.

## Tables

| Table | Description |
|---|---|
| `ncbi_assemblies` | one assembly: accession, organism, submitter, assembly level, genome size, GC, gene counts, FTP path |
| `ncbi_taxonomy` | one taxon: name, rank, parent, and the lineage flattened into species/genus/family/order/class/phylum/kingdom/superkingdom |
| `ncbi_ani` | average nucleotide identity against type material — whether an assembly is the species it claims to be |
| `ncbi_checkm` | CheckM completeness and contamination for every prokaryotic assembly |
| `ncbi_fcs` | Foreign Contamination Screen: how much of an assembly came from something else, by division |
| `ncbi_species_genome_size` | the expected genome size range per species, which is how NCBI spots a submission of the wrong size |

## GenBank and RefSeq are not two datasets

They are one archive and a curated view of it, and conflating them double-counts everything.

**GenBank** (`GCA_` accessions) is the archive of record. Whatever a submitter deposited stays
exactly as deposited; nobody but the submitter may change it, and nothing is ever deleted — only
suppressed. **RefSeq** (`GCF_` accessions) is NCBI's own derivative: a subset of GenBank that passed
quality screening, re-annotated by NCBI's pipeline so that gene models are comparable across
species. An assembly in both archives has the same sequence under two accessions, paired through
`gbrs_paired_asm`.

So count GenBank when you want "what exists", and RefSeq when you want "what NCBI will vouch for".
The `source` column leads the sort key precisely so that either question reads one range.

## The withdrawn assemblies are the interesting ones

`historical` rows come from NCBI's `*_historical` files: assemblies that were suppressed or
replaced. They are kept because an accession cited in a 2015 paper is often one of these, and
without the row the citation looks like a typo rather than a withdrawal. `asm_not_live_date` says
when it stopped being current and `excluded_from_refseq` usually says why — most often contamination
or a misidentified organism.

Every query that counts "how many genomes are there" should say `WHERE NOT historical`, and every
query that resolves an accession from the literature should not.

## `superkingdom` is domains for life and realms for viruses

`ncbi_taxonomy.superkingdom` is NCBI's own name for the last field of `rankedlineage.dmp`, kept so
that people who know the file can find it, but it holds two different ranks. Cellular life gets its
**domain** — `Bacteria`, `Archaea`, `Eukaryota` — which NCBI's `rank` column now calls `domain`,
the word *superkingdom* having been retired. Viruses get their **realm** instead: `Riboviria`,
`Duplodnaviria`, `Varidnaviria` and nine smaller ones.

So `WHERE superkingdom = 'Viruses'` matches nothing at all, which is the kind of filter that returns
a clean empty result and gets believed. Viruses are everything under taxid 10239, whose own rank is
`acellular root`. The field is empty for the ~40,000 taxa on the unclassified and
artificial-sequence branches.

## A large part of the archive is wrong, and the data says so

This is the dataset's real subject. Public genomes are submitted by thousands of labs with no
central quality gate, and NCBI runs three independent checks over all of them:

- **`ncbi_checkm`** asks whether the genome is all there. CheckM counts the single-copy marker genes
  a lineage must have exactly one of: markers missing means incomplete, markers duplicated means two
  organisms were assembled together. The conventional bar is completeness ≥ 90 and contamination
  < 5, and a substantial minority of the archive does not clear it.
- **`ncbi_ani`** asks whether it is the right species. A type strain is the physical specimen that
  defines a prokaryotic name; ~95% average nucleotide identity is the species boundary. NCBI
  compares every prokaryotic assembly against the type assemblies and records both what the
  submitter declared and what the genome actually matches best. When `taxonomy_check_status` is not
  `OK`, the organism name in the archive is wrong.
- **`ncbi_fcs`** asks what else is in there. Sequencing picks up the host of a parasite, a reagent's
  bacterium, the lab's other project, the adaptors themselves. The per-division columns are
  contaminant bases, so a plant assembly with a large `prok` is a plant assembly with bacteria in it.

`queries/` works through each of these.

## `na` is not zero

Every NCBI report writes the string `na` for anything missing, and it appears in numeric columns.
Loading that as zero would be a silent disaster — a genome of length zero, an ANI of 0%, a
completeness of 0% all read as measurements rather than absences, and they would drag every average
in the table. The loader turns `na` into `NULL` for the columns where zero would be a claim
(`genome_size`, `gc_percent`, the gene counts, every ANI and CheckM score) and into `0` for the
columns where it is an honest count (`replicon_count`, the FCS contaminant lengths). The monitor
checks both halves of that.

Dates work the same way as elsewhere in the collection: the epoch, `1970-01-01`, stands for "no
date". It is the value of `asm_not_live_date` for an assembly that is still live.

## Loading

```
lib/run.sh ncbi_genomes populate --local
```

Eight files, about 3.5 GB, fetched one at a time over a single connection — NCBI asks bulk users to
take the mirrors rather than the E-utilities API and to keep concurrency low, and there is nothing
here slow enough to need more. Every table is replaced wholesale from a staging table on each run
rather than appended to, because these files are snapshots of the current archive rather than a
changelog: assemblies are suppressed as well as added, and an append-only load would keep resurrecting
records NCBI has withdrawn.
