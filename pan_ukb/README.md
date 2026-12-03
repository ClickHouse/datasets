# Pan-UK Biobank — GWAS of 7,221 traits across six ancestry groups

UK Biobank follows half a million people with genotypes, biomarkers, diagnoses, prescriptions and
questionnaires. Pan-UKB ran a genome-wide association study of every one of 7,221 phenotypes in
each of six genetic ancestry groups — African, Admixed American, Central/South Asian, East Asian,
European and Middle Eastern — and meta-analysed them. These are the summary statistics: for each
phenotype and each of ~28 million variants, the allele frequency, effect size, standard error and
p-value in every group and in the meta-analysis.

## Tables

| Table | Rows | Description |
|---|---|---|
| `pan_ukb_sumstats` | ~200 B | one row per (phenotype, variant) |
| `pan_ukb_phenotypes` | 7,221 | what each phenotype is, case/control counts per group, QC, heritability; all 82 manifest fields in `fields` |
| `pan_ukb_files` | 7,221 | the ledger: each phenotype file loaded, with its line count |

p-values are stored as −log10 (`neglog10_pval_*`): 7.3 is genome-wide significance. Use the
`_meta_hq` columns — the meta-analysis over the groups that passed QC for that phenotype — unless
there is a reason not to. Positions are GRCh37, as Pan-UKB publishes them. Sorted by phenotype and
position, so one phenotype's Manhattan plot is a contiguous range; a variant across all phenotypes
(a PheWAS) reads the key column of every phenotype.

## Where it comes from

`s3://pan-ukb-us-east-1` (AWS Open Data): `sumstats_release/phenotype_manifest.tsv.bgz` and the
7,221 `sumstats_flat_files/*.tsv.bgz`, 6.7 TiB. Each file's header is checked and its lines counted
in the same pass that loads it. Not loaded: the per-variant QC metrics, LD matrices and the Hail
tables.

## License

CC BY 4.0: *"The GWAS results data produced by the Pan-UKB are available free of restrictions under
the Creative Commons Attribution 4.0 International (CC BY 4.0)"*, with two conditions from the same
page — use is bound by UK Biobank's terms, and users agree not to attempt to re-identify
participants. Cite the Pan-UKB team, https://pan.ukbb.broadinstitute.org (Karczewski et al.).

## Updates

None: a frozen release.
