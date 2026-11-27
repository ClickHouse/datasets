#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Release 28: 61.0 M sequences (48.1 M active), 283.7 M cross-references.
# The release notes' count (source_rows) covers active and inactive sequences together, and is off
# by a handful (release 28: 61,026,481 stated, 61,026,468 in the files); rows is what was parsed.
assert_query "every sequence of the release is here" "
    WITH (SELECT argMax((source_rows, rows), loaded_at) FROM \`$DB\`.rnacentral_releases FINAL WHERE table_name = 'rnacentral_sequences') AS l
    SELECT (SELECT count() FROM \`$DB\`.rnacentral_sequences) = l.2 AND abs(toInt64(l.1) - toInt64(l.2)) * 10000 < l.1"
assert_query "most sequences are active" "
    SELECT countIf(active) > 0.7 * count() FROM \`$DB\`.rnacentral_sequences"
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
