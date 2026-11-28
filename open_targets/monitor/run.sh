#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

latest="$(ch_query "SELECT max(release) FROM \`$DB\`.ot_releases FINAL")"
for f in "$DATASET_DIR"/ot_*.sql; do
    t="$(basename "$f" .sql)"; [ "$t" != ot_releases ] || continue
    assert_query "$t holds the release's rows" "
        SELECT (SELECT argMax(source_rows, loaded_at) FROM \`$DB\`.ot_releases FINAL WHERE release = '$latest' AND dataset = '${t#ot_}')
             = (SELECT count() FROM \`$DB\`.$t)"
done
assert_query "excluded datasets stay excluded" "
    SELECT count() = 0 FROM system.tables WHERE database = '$DB' AND name = 'ot_evidence_cancer_gene_census'"
# TP53 (ENSG00000141510) is among the targets most strongly associated with cancer.
assert_query "TP53 is strongly associated with cancer" "
    SELECT max(associationScore) > 0.8 FROM \`$DB\`.ot_association_overall_indirect WHERE targetId = 'ENSG00000141510'"
monitor_finish
