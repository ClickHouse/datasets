#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Fifty Parquet files of a billion rows each, 2.05 TB, read straight out of a public S3 bucket.
#
# Nothing is staged on local disk. Each file is one INSERT ... SELECT FROM s3(...) and is recorded
# in textbench_files when it lands, so an interrupted run resumes at the file it reached.
#
#   TB_PARTS=1    load only part_000 (the benchmark's 1B tier); 10 is its 10B tier
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

# Everything below is inside main() so that editing this file during a run that takes days cannot
# corrupt the running copy: bash reads a script by byte offset as it executes, but a function body
# is parsed in full before any of it runs.
main() {
    local part n=0 failed=0
    for part in $(tb_parts); do
        if tb_import "$part"; then n=$((n + 1)); else failed=$((failed + 1)); fi
    done
    log "done: $(table_rows textbench) rows from $(table_rows textbench_files) file(s), $failed failure(s)"
    [ "$failed" = 0 ]
}

main "$@"
