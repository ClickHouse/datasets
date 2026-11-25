#!/usr/bin/env bash
# runner: inline
# aws-role: worker
# mode: once
# timeout: 48h
# Imports the historical archive, then backfills the 90 days the AWS API still remembers.
#
# The archive is the long part and it needs no credentials: it is read from SPOT_ARCHIVE
# (~/spot-history by default), 38 GB in five formats covering 2014 to 2024. Each unit - a year's
# tar, a month of SpotLake, a month of API JSON - is imported once and recorded in
# spot_prices_sources, so an interrupted run resumes at the unit it reached.
#
# The placement scores are a third thing, in their own table: fourteen months of "could I
# actually get N of these", from SpotLake's FGCS reproducibility artifact on Zenodo. 5.4 GB,
# fetched once, and it reaches to August 2026 - well past where the price archive stops.
#
# The API backfill needs AWS credentials and only reaches back 90 days, which is all
# describe-spot-price-history will return. Without credentials it is skipped with a warning
# rather than failing the run: the archive is the part that cannot be re-fetched.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse unzip xz wget python3
pip_install pandas
create_tables

# Everything below is inside main() ON PURPOSE. bash reads a script incrementally, by byte
# offset, while running it, so editing this file during a run that takes an hour makes it resume
# in the middle of a word - which is exactly what happened on 2026-10-24, ten minutes after the
# edit and right at the end of the archive loop. A function body is parsed in full before any of
# it executes, so with main() at the bottom bash is already at EOF before the first import
# starts and no later edit can reach it.
main() {
    cd "$WORK_DIR"

    if [ -d "$SPOT_ARCHIVE" ]; then
        log "importing the archive from $SPOT_ARCHIVE"
        while read -r kind a b; do
            case "$kind" in
                tpxz)     spot_import_tpxz             || warn "tpxz: not imported" ;;
                tar)      spot_import_tar "$a"         || warn "tar $a: not imported" ;;
                json)     spot_import_json "$a"        || warn "json $a: not imported" ;;
                spotlake) spot_import_spotlake "$a" "$b" || warn "spotlake $a $b: not imported" ;;
            esac
        done < <(spot_archive_units)
        log "archive done: $(table_rows spot_prices) rows from $(table_rows spot_prices_sources) units"
    else
        warn "no archive at $SPOT_ARCHIVE; skipping the historical import"
    fi

    # The placement scores are a separate archive and a separate table: they say whether you can get
    # the capacity, not what it costs. 5.4 GB from Zenodo, fetched once. A failure here must not
    # fail the run - the prices above are the part that cannot be re-fetched.
    if spot_sps_unpack; then
        log "importing placement scores from the FGCS artifact"
        while read -r kind a b; do
            case "$kind" in
                premerge)       spot_import_sps_premerge "$a" "$b"  || warn "sps premerge $a $b: not imported" ;;
                azure-csv)      spot_import_sps_azure_csv "$a" \
                                    "$SPOT_SPS_ROOT/reference-streams/premerge-2025-06/azure/$a" \
                                    "${a%-*}" "spotlake-azure-${a##*-}" || warn "sps azure-csv $a: not imported" ;;
                azure-specific) spot_import_sps_azure_csv "specific-$a-$b" \
                                    "$SPOT_SPS_ROOT/reference-streams/azure-specific-2025-06/${a%-*}/${a#*-}/$b" \
                                    "$a" "spotlake-azure-$b" || warn "sps azure-specific $a $b: not imported" ;;
                targetcapacity) spot_import_sps_targetcapacity "$a" || warn "sps targetcapacity $a: not imported" ;;
            esac
        done < <(spot_sps_units)
        log "placement scores done: $(table_rows spot_placement_scores) rows"
    else
        warn "no FGCS artifact; skipping the placement scores"
    fi

    if command -v aws >/dev/null 2>&1 && aws sts get-caller-identity >/dev/null 2>&1; then
        log "backfilling the 90 days the API still remembers"
        for i in $(seq 90 -1 0); do
            start="$(sql_scalar "formatDateTime(today() - $i, '%FT%TZ', 'UTC')")"
            end="$(sql_scalar "formatDateTime(today() - $i + INTERVAL 1 DAY - INTERVAL 1 SECOND, '%FT%TZ', 'UTC')")"
            log "fetching $start"
            spot_fetch "$start" "$end"
        done
    else
        warn "no usable AWS credentials; skipping the live backfill (the archive is loaded regardless)"
    fi

    # The Cloud mirror fills the event feed from where the JSON archive stops (2024-06-08) to
    # wherever that collector reached - and every other silence in our own feed that it covers.
    # LAST, after the API backfill, and the order matters: the mirror only fills silences, and our
    # own 90 days are not silences once they are loaded. The other way round, the mirror would
    # fill them first and the backfill would land on top under different account-local zone
    # names, which the whole-row key keeps as distinct rows - every count there doubled.
    log "filling the AWS event feed's holes from the Cloud mirror"
    spot_import_cloud || warn "Cloud mirror: not finished; re-run populate or let update resume it"
    log "done: $(table_rows spot_prices) rows"
}

main "$@"
