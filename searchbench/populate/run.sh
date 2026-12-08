#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Fifty Parquet files of a billion rows each, 2.05 TB, read straight out of a public S3 bucket.
#
# Each file is one INSERT ... SELECT FROM s3(...), recorded in searchbench_files when it lands, so
# an interrupted run resumes at the file it reached. textbench took 12.7 hours for the same files.
#
#   SB_PARTS=1    load only part_000, for a smoke test - never for the published table
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

# Inside main() so that editing this file during a multi-hour run cannot corrupt the running copy.
main() {
    local part failed=0
    for part in $(sb_parts); do
        sb_import "$part" || failed=$((failed + 1))
    done
    log "done: $(table_rows searchbench) rows from $(table_rows searchbench_files) file(s), $failed failure(s)"
    [ "$failed" = 0 ]
}

main "$@"
