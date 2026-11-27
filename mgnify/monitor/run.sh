#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

for f in "$DATASET_DIR"/mgnify_*.sql; do
    t="$(basename "$f" .sql)"; [ "$t" != mgnify_files ] || continue
    assert_query "$t holds its Parquet file's rows" "
        SELECT (SELECT argMax(rows, loaded_at) FROM \`$DB\`.mgnify_files FINAL WHERE file = 'mgy_${t#mgnify_}.parquet')
             = (SELECT count() FROM \`$DB\`.$t)"
done
# STATS.md of release 2026_07: 5,739,566,171 proteins.
assert_query "every protein sequence is here" "SELECT count() >= 5739566171 FROM \`$DB\`.mgnify_protein_sequences"
monitor_finish
