#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 300G
# mode: once
# Loads the AMPLab Big Data Benchmark text data (tiny, 1node and 5nodes scales).
# The files are zlib-compressed CSV in s3://big-data-benchmark (public bucket, but the S3 API
# requires signed requests: AWS credentials from the environment/instance role are used).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse aws
create_tables
cd "$WORK_DIR"
for size in tiny 1node 5nodes; do
    for t in rankings uservisits; do
        log "downloading $size/$t"
        aws s3 sync --no-progress --only-show-errors "s3://big-data-benchmark/pavlo/text-deflate/$size/$t/" "$size/$t/" \
            || aws s3 sync --no-progress --only-show-errors --no-sign-request "s3://big-data-benchmark/pavlo/text-deflate/$size/$t/" "$size/$t/"
        r2_upload_dir "$size/$t" "$(r2_raw_prefix "$size/$t")"
        s="$(create_staging "amplab_${t}_$size")"
        # .deflate files are zlib streams, which ClickHouse calls 'deflate'.
        ch_insert_local "$s" "SELECT * FROM file('$size/$t/*.deflate', CSV, '$(ch_query "SELECT arrayStringConcat(groupArray(name || ' ' || type), ', ') FROM system.columns WHERE database = '$DB' AND table = 'amplab_${t}_$size'")', 'deflate')"
        replace_from_staging "amplab_${t}_$size" "$s"
        rm -rf "$size/$t"
        log "amplab_${t}_$size: $(table_rows "amplab_${t}_$size") rows"
    done
done
