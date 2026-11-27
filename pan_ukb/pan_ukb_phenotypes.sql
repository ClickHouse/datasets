-- The 7,221 phenotypes of Pan-UK Biobank, from phenotype_manifest.tsv.bgz: what each is, how many
-- cases and controls each ancestry group had, which groups passed QC, and heritability estimates.
-- The manifest's 82 columns are all in `fields`; the ones most queries need are columns too.
ATTACH TABLE datasets.pan_ukb_phenotypes UUID 'e91d0475-6cd4-50a6-8e3b-684fecb5707e'
(
    phenotype String COMMENT 'Key into pan_ukb_sumstats',
    trait_type LowCardinality(String) COMMENT 'biomarkers, continuous, categorical, icd10, phecode, prescriptions',
    phenocode String,
    pheno_sex LowCardinality(String),
    description String,
    category String,
    n_cases_full_cohort_both_sexes Nullable(UInt32),
    pops_pass_qc Array(LowCardinality(String)),
    fields Map(String, String) COMMENT 'Every column of the manifest by name'
)
ENGINE = MergeTree
ORDER BY phenotype
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
