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
# does not start unless the instance role or the configured AWS credentials can read it, and says
# so rather than failing obscurely. See the README for what to set and what it costs.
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
ensure_prereqs aws
if ! arxiv_s3_ready; then
    log "no AWS credentials, so the full contents are skipped - metadata and abstracts are loaded"
    log "attach an instance role that can read s3://arxiv, or set AWS_* in config.env; see arxiv/README.md"
    exit 0
fi

mapfile -t done_keys < <(ch_query "SELECT key FROM \`$DB\`.arxiv_tarballs FINAL" 2>/dev/null | sort -u)
# A set lookup, not `printf ... | grep -qx`. Under `set -o pipefail` that pipeline is a trap:
# grep -q exits on the first match, printf is killed by SIGPIPE as soon as the list is bigger
# than the 64 KB pipe buffer, and the pipeline's status becomes 141 - so the test reads as
# false exactly when it is true, and only once the list grows past a page. rum_archive had
# 3,682 entries and therefore re-loaded its entire five-year history every night since
# 2026-10-12, twelve times over, 22.5 billion rows where 2.1 billion was the answer.
declare -A have_key=()
for k in ${done_keys[@]+"${done_keys[@]}"}; do have_key["$k"]=1; done
# Not < <(arxiv_manifest src): a process substitution's failure is invisible, and an empty list
# would be reported as "every source tarball is already loaded".
manifest="$(arxiv_manifest src)" || die "no manifest, so no way to tell what is new"
[ -n "$manifest" ] || die "the src manifest lists no tarballs"
units=()
while IFS=$'\t' read -r name size; do
    [ -n "$name" ] || continue
    # The manifest's <filename> is already "src/arXiv_src_0001_001.tar"; prefixing it again
    # asked S3 for src/src/... and every download failed with a warning rather than an error.
    key="$name"
    [ -z "${have_key["$key"]:-}" ] || continue
    units+=("$key")
done <<< "$manifest"
[ ${#units[@]} -gt 0 ] || { log "every source tarball is already loaded"; exit 0; }
[ -z "${ARXIV_TARBALLS:-}" ] || units=("${units[@]:0:$ARXIV_TARBALLS}")

export DATASETS_NO_LOCK=1
log "${#units[@]} source tarballs to fetch (~500 MB each, requester-pays), ${ARXIV_S3_JOBS} at a time"
printf '%s\n' "${units[@]}" | xargs -P "$ARXIV_S3_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows arxiv_papers) papers, $(table_rows arxiv_text) with source"
