#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 2026-11: 9.36 M variant rows (4.6 M variants on each of two assemblies), 6.9 M submissions.
assert_min_rows clinvar_variants 9000000
assert_min_rows clinvar_submissions 4000000

for t in clinvar_variants clinvar_submissions; do
    assert_query "$t: the newest load matches the file's own line count" "
        SELECT rows = source_rows AND rows = (SELECT count() FROM \`$DB\`.$t)
        FROM \`$DB\`.clinvar_snapshots FINAL WHERE table_name = '$t' ORDER BY loaded_at DESC LIMIT 1"
    assert_query "$t: loaded within three weeks" "
        SELECT max(source_modified) >= now() - INTERVAL 21 DAY FROM \`$DB\`.clinvar_snapshots FINAL WHERE table_name = '$t'"
done

# Not unique in the source: OMIM's submissions repeat an SCV within one variant (6 of 6.9 M on
# 2026-11-22), and pseudoautosomal variants are listed once on X and once on Y (4,914 alleles).
assert_query "submissions repeat only where ClinVar repeats them" "
    SELECT count() - uniqExact(scv) < 100 FROM \`$DB\`.clinvar_submissions"
assert_query "one row per allele per assembly and chromosome" "
    SELECT count() = uniqExact(assembly, chromosome, allele_id) FROM \`$DB\`.clinvar_variants"
# Read positionally: columns shifted by one would put chromosome names in `assembly` and review
# statuses in `clinical_significance`. These catch it.
assert_query "assemblies are GRCh38, GRCh37 and a few others" "
    SELECT countIf(assembly IN ('GRCh38', 'GRCh37')) / count() > 0.99 FROM \`$DB\`.clinvar_variants"
assert_query "the two current assemblies hold about the same variants" "
    SELECT countIf(assembly = 'GRCh38') / countIf(assembly = 'GRCh37') BETWEEN 0.95 AND 1.05 FROM \`$DB\`.clinvar_variants"
# '' is ClinVar's '-': no germline classification at all (5% of rows - somatic or oncogenicity only).
assert_query "review statuses are ClinVar's" "
    SELECT countIf(review_status = '' OR review_status LIKE 'criteria provided%' OR review_status LIKE 'no %'
                   OR review_status IN ('reviewed by expert panel', 'practice guideline')) = count()
    FROM \`$DB\`.clinvar_variants"
assert_query "evaluation dates were parsed" "
    SELECT countIf(last_evaluated IS NOT NULL) / count() > 0.5 AND max(last_evaluated) <= today()
    FROM \`$DB\`.clinvar_variants"
# TP53 R248Q, one of the most frequent cancer mutations: pathogenic on both assemblies, chr17.
assert_query "TP53 R248Q is pathogenic on chromosome 17" "
    SELECT count() = 2 AND countIf(clinical_significance = 'Pathogenic') = 2 AND countIf(chromosome = '17') = 2
    FROM \`$DB\`.clinvar_variants WHERE rs_id = 11540652 AND name LIKE '%p.Arg248Gln%'"
# Every germline classification is built from submissions that are here. Variants with none
# (somatic/oncogenicity only, '' here) have no germline submission rows.
assert_query "submissions exist for the classified variants" "
    SELECT countIf(variation_id NOT IN (SELECT variation_id FROM \`$DB\`.clinvar_submissions)) / count() < 0.01
    FROM (SELECT DISTINCT variation_id FROM \`$DB\`.clinvar_variants WHERE assembly = 'GRCh38' AND clinical_significance != '')"

monitor_finish
