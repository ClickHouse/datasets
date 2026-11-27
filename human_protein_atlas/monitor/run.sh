#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows hpa_genes 19000
assert_min_rows hpa_rna_expression 10000000
assert_min_rows hpa_transcript_expression 1000000
assert_min_rows hpa_ihc 500000
assert_min_rows hpa_subcellular 10000
for t in hpa_genes hpa_rna_expression hpa_transcript_expression hpa_ihc hpa_subcellular; do
    assert_query "$t: the newest load's rows match the table" "
        SELECT (SELECT argMax(rows, loaded_at) FROM \`$DB\`.hpa_releases FINAL WHERE table_name = '$t') = (SELECT count() FROM \`$DB\`.$t)"
done
assert_unique hpa_genes ensembl
assert_query "all seven RNA datasets are present" "
    SELECT uniqExact(dataset) = 7 FROM \`$DB\`.hpa_rna_expression"
assert_query "tissue and sample ids were parsed from the transcript header" "
    SELECT countIf(tissue = '' OR sample_id = 0) = 0 FROM \`$DB\`.hpa_transcript_expression"
# Albumin is the liver's protein: by far its highest consensus tissue nTPM is in liver.
assert_query "ALB is expressed highest in the liver" "
    SELECT argMax(sample, normalized) = 'liver' FROM \`$DB\`.hpa_rna_expression
    WHERE dataset = 'tissue_consensus' AND gene = 'ALB'"
monitor_finish
