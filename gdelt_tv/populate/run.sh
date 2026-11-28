#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Every day of GDELT's Television News Ngram 2.0: 5,605 daily inventories from 2009-06-04 to
# 2024-10-10, 9,244,233 gzipped files, about 28 billion rows. Days are loaded newest first, a few
# at a time, each one completely or not at all; gdelt_tv_days remembers every day that landed, so
# the run can be stopped and started at will.
#
#   GDELT_TV_JOBS=3                 days in flight (default 3)
#   GDELT_TV_FETCH_JOBS=8           concurrent downloads within a day (default 8)
#   GDELT_TV_FROM=20090601          first day asked for (YYYYMMDD)
#   GDELT_TV_TO=20241010            last day asked for (default: four days ago, UTC - see below)
#   GDELT_TV_DAYS=5                 stop after this many pending days - smoke tests only
#   GDELT_TV_ACCEPT_MISSING=D1,D2   record these days even though some files are 404 at the source
#   GDELT_TV_TOKEN_SUFFIX=-r2       deliberately reload days already in the table (after deleting them)
#
# Every calendar day not in the ledger is asked for, not only the ones known to exist: a day
# without an inventory costs one 404, there are about 1,300 of them between the start and today,
# and asking means a day GDELT fills in later is found without anyone having to know about it.
#
# Not the last three days. GDELT rewrites the inventories of the most recent 72 hours every half
# hour as programmes finish processing (24-48 hours after broadcast), so a recent day loaded now
# would be recorded as complete with half its programmes, and the ledger would never ask for it
# again. Four days back is past the window. Irrelevant while the archive is frozen; it is the
# difference between right and quietly short the week it resumes.
#
# Duration, measured 2026-11-28: a 2024 day is ~2,500 files and 50 MB and takes 50-70 seconds to
# download at 8 connections and 7-11 seconds to insert (525 MB peak memory); 2009 days are a
# fifth of that. At three days in flight (24 connections, ~120 small files a second) the 9.2
# million files take about a day, two at most. Run it under systemd-run, not from a session.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    gdelt_tv_load_day "$2"
    exit $?
fi

ensure_prereqs clickhouse curl gzip
create_tables
gdelt_tv_prepare
rm -f "$(gdelt_tv_blocked_marker)" "$WORK_DIR"/missing-*.txt "$WORK_DIR/consecutive_failures"
rm -rf "$WORK_DIR"/day-*

# The canary. The newest day already loaded must still have an inventory; if it is 404 now, the
# source has moved or gone, and every pending day would come back 404 and be skipped as "no data"
# - the silent empty run. Stop instead.
last="$(ch_query "SELECT formatDateTime(max(day), '%Y%m%d') FROM \`$DB\`.gdelt_tv_days FINAL WHERE day > '1970-01-01'")"
if [ -n "$last" ] && [ "$last" != 19700101 ]; then
    code="$("${GDELT_TV_CURL[@]}" -o /dev/null -w '%{http_code}' "$GDELT_TV_BASE/$last.txt" 2>/dev/null)" || true
    [ "$code" = 200 ] || die "the inventory of $last, which is loaded, now answers HTTP ${code:-000}; the source has moved or is refusing us"
fi

done_f="$WORK_DIR/loaded.txt"
ch_query "SELECT formatDateTime(day, '%Y%m%d') FROM \`$DB\`.gdelt_tv_days FINAL" | sort -u > "$done_f"
to="${GDELT_TV_TO:-$(date -u -d '4 days ago' +%Y%m%d)}"
mapfile -t todo < <(
    d="$GDELT_TV_FROM"
    while [ "$d" -le "$to" ]; do echo "$d"; d="$(date -u -d "$d + 1 day" +%Y%m%d)"; done \
        | grep -v -x -F -f "$done_f" | sort -r
)
[ ${#todo[@]} -gt 0 ] || die "no days between $GDELT_TV_FROM and $to are pending - that cannot happen while today is not loaded; check GDELT_TV_FROM/GDELT_TV_TO"
[ -z "${GDELT_TV_DAYS:-}" ] || todo=("${todo[@]:0:$GDELT_TV_DAYS}")

export DATASETS_NO_LOCK=1
jobs="${GDELT_TV_JOBS:-3}"
log "${#todo[@]} days to ask for ($(wc -l < "$done_f") already loaded), $jobs at a time"
printf '%s\n' "${todo[@]}" | xargs -P "$jobs" -n 1 "$DATASET_DIR/populate/run.sh" --unit || true

[ ! -e "$(gdelt_tv_blocked_marker)" ] || die "stopped: $(cat "$(gdelt_tv_blocked_marker)")"
ch_query "SELECT formatDateTime(day, '%Y%m%d') FROM \`$DB\`.gdelt_tv_days FINAL" | sort -u > "$done_f"
if ls "$WORK_DIR"/missing-*.txt >/dev/null 2>&1; then
    die "days with files missing at the source (404), not recorded: $(ls "$WORK_DIR"/missing-*.txt | sed -E 's#.*/missing-([0-9]+)\.txt#\1#' | tr '\n' ' ') - see $WORK_DIR/missing-<day>.txt; accept with GDELT_TV_ACCEPT_MISSING"
fi
[ -s "$done_f" ] || die "the ledger is still empty after the run: every inventory was 404 or failed"
log "done: $(wc -l < "$done_f") days, $(table_rows gdelt_tv_ngrams) rows, $(table_rows gdelt_tv_shows) programmes"
