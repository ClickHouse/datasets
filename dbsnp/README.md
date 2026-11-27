# dbSNP — every catalogued human genetic variant and its rs number

dbSNP is NCBI's catalogue of short human genetic variation, and the source of the `rs` numbers by
which variants are named everywhere — in papers, genotyping arrays, GWAS, consumer genetics. Build
157 holds about 1.2 billion reference SNP records: where each sits on the genome, which alleles
it has, which genes it falls in and what it does to them, its frequency in each study that
reported one (1000 Genomes, gnomAD, TOPMed, ALFA, the Korean, Japanese and many other population
projects), and its ClinVar clinical significance.

## Tables

| Table | Rows | Description |
|---|---|---|
| `dbsnp_variants` | ~2.4 B | one row per RS record per assembly (GRCh38 and GRCh37) |
| `dbsnp_files` | one per load | which build and file each assembly was loaded from |

Records are as dbSNP publishes them, not split: `alts` can hold several alleles, and the
per-allele columns — `freq` and the `clinical_*` arrays — are aligned with `[ref] + alts`, so
element 1 is the reference allele. `freq` is a map from study to that list:
`freq['GnomAD'][2]` is the first alternate allele's gnomAD frequency. `rs` is numeric:
`rs = 7412` is rs7412. Sorted by `(assembly, chrom, pos)`.

## Where it comes from

The VCF release at [ftp.ncbi.nlm.nih.gov/snp/latest_release/VCF](https://ftp.ncbi.nlm.nih.gov/snp/latest_release/VCF/)
(`GCF_000001405.40.gz` for GRCh38, `.25` for GRCh37, ~28 GB each), streamed through
`lib/bio/vcf2tsv`; the parser's record count is checked against the rows loaded. dbSNP's JSON
release, which also carries submitter (ss) records and merge history, is not loaded.

## Licence

Public domain (NCBI places no restrictions on the use or redistribution of the data).

## Updates

Monthly check, a reload when a new build appears (build 157 was published 2024-12).
