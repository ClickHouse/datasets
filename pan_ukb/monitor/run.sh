#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows pan_ukb_phenotypes 7000
assert_query "every phenotype is loaded" "
    SELECT (SELECT count() FROM \`$DB\`.pan_ukb_files FINAL) = (SELECT count() FROM \`$DB\`.pan_ukb_phenotypes)"
# Rows per phenotype must equal its file's lines; uniqExact over the key, because a retried file's
# first rows collapse only when parts merge (ReplacingMergeTree). Checked on one phenotype.
assert_query "albumin's GWAS is exactly its file" "
    SELECT (SELECT records FROM \`$DB\`.pan_ukb_files FINAL WHERE phenotype = 'biomarkers-30600-both_sexes-irnt')
         = (SELECT uniqExact(chrom, pos, ref, alt) FROM \`$DB\`.pan_ukb_sumstats WHERE phenotype = 'biomarkers-30600-both_sexes-irnt')"
# Albumin is made in the liver; its strongest GWAS signal is near the albumin gene cluster on
# chromosome 4 - a sanity check that positions, p-values and phenotypes line up.
assert_query "albumin has genome-wide significant hits" "
    SELECT max(neglog10_pval_meta_hq) > 50 FROM \`$DB\`.pan_ukb_sumstats WHERE phenotype = 'biomarkers-30600-both_sexes-irnt'"
monitor_finish
