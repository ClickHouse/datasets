#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 10G
# mode: once
# timeout: 48h
# Regenerates the AMPLab Big Data Benchmark's rankings and uservisits tables at all three
# published scales - 109 million and 940 million rows - and loads them.
#
# Nothing is downloaded. Berkeley's S3 bucket returns 403 to everything and the benchmark's
# own page is a 404; what survives is the specification, and gen.c rebuilds data to it. See
# the README for exactly how far that is from the original, which is further than it looks.
#
#   AMPLAB_ONLY="tiny 1node"   only these scales
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse gcc
create_tables
amplab_build

for spec in $AMPLAB_SCALES; do
    IFS=: read -r scale pages visits <<<"$spec"
    if [ -n "${AMPLAB_ONLY:-}" ] && [[ " $AMPLAB_ONLY " != *" $scale "* ]]; then continue; fi
    amplab_load rankings   "$scale" "$pages" "$visits"
    amplab_load uservisits "$scale" "$pages" "$visits"
done
log "done: $(ch_query "SELECT sum(rows) FROM system.parts WHERE database = '$DB' AND active AND table LIKE 'amplab_%'") rows"
