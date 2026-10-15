#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Metadata and abstracts for every arXiv paper, then - if AWS credentials are set - the authors'
# source for the full contents.
#
#   ARXIV_SKIP_TEXT=1      metadata only
#   ARXIV_S3_JOBS=4        source tarballs in flight
#   ARXIV_TARBALLS=10      stop after this many tarballs
#
# The two halves have very different terms. Metadata is free over OAI-PMH. Full contents come
# from a requester-pays S3 bucket - about 11 TB, billed to whoever downloads it - so that half
# does not start unless AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY are set, and says so rather
# than failing obscurely. See the README for what to set and what it costs.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    arxiv_load_tarball "$2"
    exit $?
fi

ensure_prereqs clickhouse python3 curl
create_tables

arxiv_harvest arxiv_papers

if [ "${ARXIV_SKIP_TEXT:-0}" = 1 ]; then
    log "ARXIV_SKIP_TEXT=1; stopping after metadata"
    exit 0
fi
if ! arxiv_s3_ready; then
    log "no AWS credentials, so the full contents are skipped - metadata and abstracts are loaded"
    log "set AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY in config.env; see arxiv/README.md"
    exit 0
fi
ensure_prereqs aws

mapfile -t done_keys < <(ch_query "SELECT key FROM \`$DB\`.arxiv_tarballs FINAL" 2>/dev/null | sort -u)
units=()
while IFS=$'\t' read -r name size; do
    [ -n "$name" ] || continue
    key="src/$name"
    printf '%s\n' "${done_keys[@]}" | grep -qx "$key" && continue
    units+=("$key")
done < <(arxiv_manifest src)
[ ${#units[@]} -gt 0 ] || { log "every source tarball is already loaded"; exit 0; }
[ -z "${ARXIV_TARBALLS:-}" ] || units=("${units[@]:0:$ARXIV_TARBALLS}")

export DATASETS_NO_LOCK=1
log "${#units[@]} source tarballs to fetch (~500 MB each, requester-pays), ${ARXIV_S3_JOBS} at a time"
printf '%s\n' "${units[@]}" | xargs -P "$ARXIV_S3_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows arxiv_papers) papers, $(table_rows arxiv_text) with source"
