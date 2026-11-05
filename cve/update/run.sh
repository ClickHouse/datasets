#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 25 * * * *
# timeout: 4h
# Applies the CVE Program's hourly delta, refreshes CISA's known-exploited list, and takes the
# day's EPSS scores.
#
# The delta is whole records, not diffs. Every CVE that changed in the last hour appears in full,
# so applying it is an ordinary insert and the ReplacingMergeTree collapses the older copy on
# merge. That is also why the child tables' sort keys identify a row rather than merely locate
# it: a re-filed record must replace its own rows, not add to them.
#
# A deleted claim still needs final. If a CNA removes a product from a record, the old row has
# nothing to replace it and survives until a full reload from populate. Deletions are rare and a
# periodic populate is the remedy; this is the cost of taking the cheap path hourly.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl unzip
create_tables
cd "$WORK_DIR"

url="$(cve_release_asset delta_CVEs)" || { warn "no delta asset in the newest release"; url=""; }
if [ -n "$url" ]; then
    fetch "$url" "$WORK_DIR/delta.zip"
    if n="$(cve_unpack "$WORK_DIR/delta.zip" "$WORK_DIR/delta")"; then
        log "delta: $(printf "%'d" "$n") changed records"
        glob="$WORK_DIR/delta/**/CVE-*.json"
        cve_load_records "$glob" cve            cve_select            || warn "cve delta failed"
        cve_load_records "$glob" cve_affected   cve_affected_select   || warn "cve_affected delta failed"
        cve_load_records "$glob" cve_references cve_references_select || warn "cve_references delta failed"
        cve_load_records "$glob" cve_metrics    cve_metrics_select    || warn "cve_metrics delta failed"
    fi
    rm -rf "$WORK_DIR/delta" "$WORK_DIR/delta.zip"
fi

cve_load_kev || warn "KEV not refreshed"

# Only recent days here; see cve_epss_days for why. A day the source never published must not
# make an hourly job fail, so the loop tolerates it and the monitor watches the gap count.
for d in $(cve_epss_days "${CVE_EPSS_WINDOW:-14}"); do
    if r="$(cve_load_epss "$d")"; then log "epss $d: $(printf "%'d" "$r") scores"; fi
done
exit 0
