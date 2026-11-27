#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Release 28: 61.0 M active sequences, 283.7 M cross-references.
assert_query "every active sequence of the release is here" "
    SELECT (SELECT countIf(active) FROM \`$DB\`.rnacentral_sequences)
         = (SELECT argMax(source_rows, loaded_at) FROM \`$DB\`.rnacentral_releases FINAL WHERE table_name = 'rnacentral_sequences')"
assert_min_rows rnacentral_xrefs 250000000
assert_unique rnacentral_sequences urs
assert_query "ids are URS ids" "
    SELECT countIf(NOT match(urs, '^URS[0-9A-F]{10}\$')) = 0 FROM \`$DB\`.rnacentral_sequences"
assert_query "every cross-reference points to a sequence" "
    SELECT countIf(urs NOT IN (SELECT urs FROM \`$DB\`.rnacentral_sequences)) = 0
    FROM \`$DB\`.rnacentral_xrefs WHERE urs LIKE 'URS00000%'"
assert_query "RNA types and taxa were read" "
    SELECT countIf(rna_type = '') / count() < 0.01 AND countIf(tax_id = 0) / count() < 0.01 FROM \`$DB\`.rnacentral_xrefs"
assert_query "sequences are nucleotides" "
    SELECT countIf(NOT match(sequence, '^[ACGTNRYKMSWBDHV]+\$')) / count() < 0.001
    FROM \`$DB\`.rnacentral_sequences WHERE urs LIKE 'URS00000%'"
monitor_finish
