#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Every daily file of the archive.org item `third-eye`: about 3,200 days of the raw chyron feed
# (53 GB) and as many of the filtered one (1.9 GB), from 2017-08-25. Newest month first. Safe to
# interrupt and re-run at any point: the ledger says which files are in, a month is moved into the
# table whole, and the gap between that move and its ledger rows is checked for on the next run.
#
# Also the daily update (update/run.sh runs this script): the work list is every file the item
# lists that is either missing from the ledger or there under a different md5, so a new day and a
# rewritten one are found the same way.
#
#   THIRD_EYE_JOBS=4               downloads in flight (default 4)
#   THIRD_EYE_KIND=chyrons|toots   one table only (default both)
#   THIRD_EYE_ONLY=2020-06,2017-   only files whose name starts with one of these prefixes - for
#                                  smoke tests; the full load is the default and has no window
#   THIRD_EYE_SETTLE_HOURS=72      how long a file's mtime must have been still before it is loaded
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--download" ]; then
    third_eye_download "$2" "$3" "$4"
    exit $?
fi

ensure_prereqs clickhouse curl python3
create_tables

rm -f "$WORK_DIR/blocked" "$WORK_DIR/rebuild.tsv"
rm -rf "$WORK_DIR/groups"
mkdir -p "$WORK_DIR/groups" "$WORK_DIR/files"
third_eye_listing

kinds="${THIRD_EYE_KIND:-chyrons toots}"
only="${THIRD_EYE_ONLY:-}"
ledger="$WORK_DIR/ledger.tsv"
third_eye_ledger > "$ledger" || die "could not read the ledger"

# Split the settled files into new (no ledger row: a month group each) and changed (a ledger row
# with another md5: the rebuild). FILENAME == ARGV[1] rather than NR == FNR, which takes every file
# for the first one when the ledger is empty - that is, on the first run.
third_eye_settled \
    | awk -F'\t' -v kinds=" $kinds " -v only="$only" -v dir="$WORK_DIR/groups" -v rebuild="$WORK_DIR/rebuild.tsv" '
        FILENAME == ARGV[1] { md5[$1] = $2; next }
        index(kinds, " " $1 " ") == 0 { next }
        only != "" {
            n = split(only, p, ","); ok = 0
            for (i = 1; i <= n; i++) if (p[i] != "" && index($2, p[i]) == 1) ok = 1
            if (!ok) next
        }
        !($2 in md5) { f = dir "/" $1 "_" substr($3, 1, 7); print >> f; close(f); next }
        md5[$2] != $5 { print >> rebuild }' "$ledger" -

mapfile -t groups < <(find "$WORK_DIR/groups" -type f -printf '%f\n' | sort -t_ -k2,2r -k1,1)
changed=0; [ ! -s "$WORK_DIR/rebuild.tsv" ] || changed="$(wc -l < "$WORK_DIR/rebuild.tsv")"
if [ ${#groups[@]} -eq 0 ] && [ "$changed" = 0 ]; then
    log "every settled file is loaded ($(wc -l < "$ledger") in the ledger)"
    exit 0
fi
log "${#groups[@]} month group(s) of new files and $changed rewritten file(s) to load"

for g in "${groups[@]}"; do
    third_eye_load_group "${g%%_*}" "$WORK_DIR/groups/$g"
done

# Rewritten files, and days the groups found in the table without a matching ledger row: one
# rebuild per table, however many days.
if [ -s "$WORK_DIR/rebuild.tsv" ]; then
    for kind in $kinds; do
        awk -F'\t' -v k="$kind" '$1 == k' "$WORK_DIR/rebuild.tsv" | sort -u > "$WORK_DIR/rebuild.$kind.tsv"
        [ ! -s "$WORK_DIR/rebuild.$kind.tsv" ] || third_eye_rebuild "$kind" "$WORK_DIR/rebuild.$kind.tsv"
    done
fi
log "done: $(table_rows third_eye_chyrons) chyrons, $(table_rows third_eye_toots) toots"
