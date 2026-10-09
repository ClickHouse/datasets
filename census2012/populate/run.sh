#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 720h
# The whole census, one source file at a time, until every one of the 244,428 is in. This is a job of
# weeks: 609 GB to download, 9.7 TB to decompress at about 1.4 MB/s per core, 265 billion rows to
# insert. It is safe to interrupt and rerun - census2012_files remembers what landed - and
# CENSUS_COMPONENTS, CENSUS_BLOCKS and CENSUS_UNITS cut it down to something smaller.
#
#   CENSUS_JOBS=8                      how many files to work on at once (default 6)
#   CENSUS_COMPONENTS=rdns,icmp_ping   only these (default: all, smallest first)
#   CENSUS_BLOCKS=1,2,3                only these /8 blocks
#   CENSUS_UNITS=20                    stop after this many files
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# One unit of work, run by the parent through xargs. Kept in this script rather than a second one so
# that there is a single definition of what loading a file means.
if [ "${1:-}" = "--unit" ]; then
    case "$2" in
        block)  census_load_block "$3" "$4" ;;
        single) census_load_single "$3" ;;
        probe)  census_load_probe "$3" ;;
        *) die "unknown unit kind: $2" ;;
    esac
    exit $?
fi

ensure_prereqs clickhouse curl zpaq
create_tables

# One unit is one single-threaded zpaq decompression at about 1.4 MB/s, so the work scales with
# cores. The default was 6 for a year because the plain_rewritable metadata lock serialised every
# write to the disk and more workers only produced more queueing - at 10 they built a 41,000-part
# backlog that stalled the writer for hours. ClickHouse#118490 and #123303 removed that constraint,
# and on a 32-core machine the measured throughput is 1,225 files/hour at 6, 4,032 at 24 and 5,880
# at 32, with CPU going 78% idle -> 16% idle and inserts never queueing. So: one per core.
jobs="${CENSUS_JOBS:-$(nproc)}"
order="${CENSUS_COMPONENTS:-IP_ID_Sequence,tcpip_fp,traceroute,syncscan,rdns,hostprobes,icmp_ping,serviceprobes}"
manifest="$(census_manifest_file)"

# What the Internet Archive item holds, which is how the service probe tars are named.
listing="$STATE_DIR/archive-files.tsv"
if [ ! -s "$listing" ]; then
    curl -sS --max-time 300 "https://archive.org/metadata/$CENSUS_ITEM" \
        | python3 -c 'import json,sys; [print(f["name"]) for f in json.load(sys.stdin)["files"] if f.get("source") == "original"]' \
        > "$listing.tmp" && mv "$listing.tmp" "$listing" || die "could not list the archive item"
fi

# Everything already in, straight from the table - the loader keeps no state of its own.
done_file="$WORK_DIR/done.txt"
ch_query "SELECT path FROM \`$DB\`.census2012_files FINAL ORDER BY path" > "$done_file"
log "$(wc -l < "$done_file") of 244428 source files are already loaded"

plan="$WORK_DIR/plan.tsv"
: > "$plan"
for comp in ${order//,/ }; do
    case "$comp" in
    traceroute|IP_ID_Sequence)
        grep -qxF "/$comp.zpaq" "$done_file" || printf 'single\t%s\t-\n' "$comp" >> "$plan"
        ;;
    serviceprobes)
        # A tar is a probe against a port; it is done when every /8 the census has for it is in.
        awk -F'\t' '$1 ~ /^\/serviceprobes\// {split($1, a, "/"); n[a[3]]++} END {for (k in n) print k"\t"n[k]}' "$manifest" \
            | sort > "$WORK_DIR/sp-expected.tsv"
        awk -F'\t' '$0 ~ /^\/serviceprobes\// {split($0, a, "/"); n[a[3]]++} END {for (k in n) print k"\t"n[k]}' "$done_file" \
            | sort > "$WORK_DIR/sp-done.tsv"
        join -t$'\t' -a1 -e0 -o 0,1.2,2.2 "$WORK_DIR/sp-expected.tsv" "$WORK_DIR/sp-done.tsv" \
            | awk -F'\t' '$2 != $3 {print "probe\tserviceprobes_"$1".tar\t-"}' >> "$plan"
        ;;
    *)
        awk -F'\t' -v c="$comp" 'BEGIN {p = "^/" c "/"} $1 ~ p {n = $1; sub(p, "", n); sub(/\.zpaq$/, "", n); print n}' "$manifest" \
            | sort -n | while read -r n; do
                [ -z "${CENSUS_BLOCKS:-}" ] || [[ ",${CENSUS_BLOCKS}," == *",$n,"* ]] || continue
                grep -qxF "/$comp/$n.zpaq" "$done_file" || printf 'block\t%s\t%s\n' "$comp" "$n"
            done >> "$plan"
        ;;
    esac
done

[ -z "${CENSUS_UNITS:-}" ] || { head -n "$CENSUS_UNITS" "$plan" > "$plan.cut"; mv "$plan.cut" "$plan"; }
total="$(wc -l < "$plan")"
[ "$total" -gt 0 ] || { log "nothing left to load"; exit 0; }
log "$total files to load, $jobs at a time"

# One process per file. A file that fails does not stop the run: it is simply not recorded, so the
# next pass picks it up again - the archive drops a connection now and then, and losing a week of
# progress to one of those would be absurd.
export DATASETS_NO_LOCK=1
failed=0
xargs -P "$jobs" -L1 "$SCRIPT_PATH" --unit < "$plan" || failed=1

loaded="$(ch_query "SELECT count() FROM \`$DB\`.census2012_files FINAL")"
log "done this pass: $loaded of 244428 source files loaded in total"
[ "$failed" = 0 ] || log "some files failed; rerun to retry them"
