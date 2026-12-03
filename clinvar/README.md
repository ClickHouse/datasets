# ClinVar — human genetic variants and what clinical laboratories say they do

ClinVar is NCBI's public archive of interpretations of human genetic variants: a laboratory
sequences a patient, finds a variant, and deposits its call — pathogenic, likely pathogenic,
uncertain significance, likely benign, benign — with the condition, the evidence and the method.
Over two thousand laboratories and research groups submit to it, and it is what clinical genetics
looks things up in.

Two tables: the aggregate classification of every variant, and every individual submission behind
it — so that agreement and disagreement between laboratories can be measured, not just read.

## Tables

| Table | Rows | Description |
|---|---|---|
| `clinvar_variants` | 9.36 M | one row per variant per genome assembly (GRCh38 and GRCh37, ~4.6 M each) |
| `clinvar_submissions` | 6.9 M | one row per submitted interpretation (SCV) |
| `clinvar_snapshots` | one per load | which weekly file each load came from |

Positions are 1-based. Variants in the pseudoautosomal regions are listed twice, on X and on Y
(4,914 alleles on 2026-11-23), and OMIM repeats a few submission accessions, both as ClinVar
publishes them. Join to gnomAD on the VCF-style allele:
`concat('chr', chromosome) = chrom AND position_vcf = pos AND ref_vcf = ref AND alt_vcf = alt`
(`queries/04`). `rs_id` joins to dbSNP; `variation_id` joins the two tables here and builds the
ClinVar URL, `https://www.ncbi.nlm.nih.gov/clinvar/variation/<variation_id>/`.

ClinVar writes `-`, `na` and `-1` for missing values; those are empty strings or NULL here.

## Where it comes from

The weekly tab-delimited reports at
[ftp.ncbi.nlm.nih.gov/pub/clinvar/tab_delimited](https://ftp.ncbi.nlm.nih.gov/pub/clinvar/tab_delimited/):
`variant_summary.txt.gz` and `submission_summary.txt.gz`. Each load counts the file's data lines
on a separate pass and refuses to swap unless the table has exactly that many rows.

The other reports there — `hgvs4variation`, `variation_allele`, `allele_gene`,
`cross_references`, and the full XML release with its evidence structure — are not loaded.

## License

Public domain in the US as a work of the US government; NCBI places no restrictions on the use or
redistribution of ClinVar data. Submitters' interpretations are their own, and ClinVar asks that
they are not presented as medical advice: this is research data, not a diagnostic tool.

## Updates

Weekly, Tuesday 11:30 UTC, when NCBI has rebuilt the files.
