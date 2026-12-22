#!/usr/bin/env bash
# runner: inline
# timeout: 30m
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Frozen releases. The shard counts are the source's own; every unit was checked against its archives when loaded.
set_of() { # <table> <shards> <dimensions>
    assert_query "$1: all $2 shards are loaded, once each" "
        SELECT sum(shards) = $2 AND uniqExact(first_shard) = count() AND max(first_shard + shards) = $2 FROM \`$DB\`.segclr_files WHERE table = '$1'"
    assert_query "$1 holds what the ledger says" "
        SELECT (SELECT count() FROM \`$DB\`.$1) = (SELECT sum(rows) FROM \`$DB\`.segclr_files WHERE table = '$1')"
    assert_query "$1: embeddings have $3 values" "SELECT min(length(embedding)) = $3 AND max(length(embedding)) = $3 FROM (SELECT embedding FROM \`$DB\`.$1 LIMIT 100000)"
}
set_of segclr_h01 10000 64
set_of segclr_minnie65_v343 10000 64
set_of segclr_minnie65_v943 50000 128
monitor_finish
