-- Pan-UK Biobank: genome-wide association summary statistics for 7,221 phenotypes across six
-- genetic ancestry groups of UK Biobank (AFR, AMR, CSA, EAS, EUR, MID), and their meta-analyses.
-- One row per (phenotype, variant). Positions are GRCh37, as Pan-UKB publishes them.
--
-- `*_meta_hq` is the meta-analysis over the ancestry groups that passed quality control for the
-- phenotype - the column most analyses should use; `*_meta` is over every group. p-values are
-- -log10: 7.3 is genome-wide significance (p = 5e-8). NULL where a group was not analysed.
--
-- ReplacingMergeTree on the whole key: a file reloaded after a failure collapses with its first
-- attempt when parts merge; until then count() can run ahead of the files' line counts.
ATTACH TABLE datasets.pan_ukb_sumstats UUID '5010ee99-b109-5e33-ab45-0b04717a3d8c'
(
    phenotype LowCardinality(String) COMMENT 'trait_type-phenocode-pheno_sex[-coding][-modifier], the file name; joins pan_ukb_phenotypes',
    chrom LowCardinality(String),
    pos UInt32,
    ref String,
    alt String,
    af_meta_hq Nullable(Float32), beta_meta_hq Nullable(Float32), se_meta_hq Nullable(Float32),
    neglog10_pval_meta_hq Nullable(Float32), neglog10_pval_heterogeneity_hq Nullable(Float32),
    af_meta Nullable(Float32), beta_meta Nullable(Float32), se_meta Nullable(Float32),
    neglog10_pval_meta Nullable(Float32), neglog10_pval_heterogeneity Nullable(Float32),
    af_AFR Nullable(Float32), af_AMR Nullable(Float32), af_CSA Nullable(Float32), af_EAS Nullable(Float32), af_EUR Nullable(Float32), af_MID Nullable(Float32),
    beta_AFR Nullable(Float32), beta_AMR Nullable(Float32), beta_CSA Nullable(Float32), beta_EAS Nullable(Float32), beta_EUR Nullable(Float32), beta_MID Nullable(Float32),
    se_AFR Nullable(Float32), se_AMR Nullable(Float32), se_CSA Nullable(Float32), se_EAS Nullable(Float32), se_EUR Nullable(Float32), se_MID Nullable(Float32),
    neglog10_pval_AFR Nullable(Float32), neglog10_pval_AMR Nullable(Float32), neglog10_pval_CSA Nullable(Float32),
    neglog10_pval_EAS Nullable(Float32), neglog10_pval_EUR Nullable(Float32), neglog10_pval_MID Nullable(Float32),
    low_confidence_AFR Nullable(Bool), low_confidence_AMR Nullable(Bool), low_confidence_CSA Nullable(Bool),
    low_confidence_EAS Nullable(Bool), low_confidence_EUR Nullable(Bool), low_confidence_MID Nullable(Bool),
    -- Binary traits only: allele frequency among cases and among controls.
    af_cases_meta_hq Nullable(Float32), af_controls_meta_hq Nullable(Float32),
    af_cases_meta Nullable(Float32), af_controls_meta Nullable(Float32),
    af_cases_AFR Nullable(Float32), af_cases_AMR Nullable(Float32), af_cases_CSA Nullable(Float32), af_cases_EAS Nullable(Float32), af_cases_EUR Nullable(Float32), af_cases_MID Nullable(Float32),
    af_controls_AFR Nullable(Float32), af_controls_AMR Nullable(Float32), af_controls_CSA Nullable(Float32), af_controls_EAS Nullable(Float32), af_controls_EUR Nullable(Float32), af_controls_MID Nullable(Float32)
)
ENGINE = ReplacingMergeTree
ORDER BY (phenotype, chrom, pos, ref, alt)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
