#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Loads the whole CVE catalogue from the CVE Program's daily bundle, plus CISA's known-exploited
# list and the full history of EPSS scores.
#
# THE BUNDLE IS THE WHOLE CATALOGUE EVERY TIME, so this is a replace rather than an append: the
# four record-derived tables are truncated and refilled. They are ReplacingMergeTrees for the
# hourly deltas' benefit, not this one's.
#
# EPSS IS THE LONG PART. One file a day since 2021-04-14 - about 1,650 of them and a few hundred
# million rows - and it resumes by date, so stopping and restarting costs only the day in flight.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl unzip
create_tables
cd "$WORK_DIR"

if [ "${CVE_SKIP_RECORDS:-0}" != 1 ]; then
    log "fetching the full CVE bundle"
    url="$(cve_release_asset all_CVEs)" || die "could not find the full bundle in the newest release"
    fetch "$url" "$WORK_DIR/all.zip"
    n="$(cve_unpack "$WORK_DIR/all.zip" "$WORK_DIR/tree")" || die "could not unpack the bundle"
    log "unpacked $(printf "%'d" "$n") CVE records"
    rm -f "$WORK_DIR/all.zip"

    glob="$WORK_DIR/tree/**/CVE-*.json"
    for t in cve cve_affected cve_references cve_metrics; do
        ch_query "TRUNCATE TABLE \`$DB\`.\`$t\`"
    done
    cve_load_records "$glob" cve              cve_select            || die "the main table failed"
    cve_load_records "$glob" cve_affected     cve_affected_select   || die "cve_affected failed"
    cve_load_records "$glob" cve_references   cve_references_select || die "cve_references failed"
    cve_load_records "$glob" cve_metrics      cve_metrics_select    || die "cve_metrics failed"
    rm -rf "$WORK_DIR/tree"
fi

cve_load_kev || warn "KEV not loaded"

days="$(cve_epss_days)"
if [ -n "$days" ]; then
    log "$(printf '%s\n' "$days" | wc -l) EPSS day(s) to load"
    for d in $days; do
        r="$(cve_load_epss "$d")" && log "epss $d: $(printf "%'d" "$r") scores"
    done
fi
log "done: $(table_rows cve) CVEs, $(table_rows cve_kev) known exploited, $(table_rows cve_epss) EPSS scores"
