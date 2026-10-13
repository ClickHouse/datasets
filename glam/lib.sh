# GLAM, Mozilla's aggregated Firefox telemetry: https://glam.telemetry.mozilla.org
#
# Entirely public - no key, no account, no quota form. The data is distributions of Firefox's own
# instrumentation (GC pauses, memory, startup, page load by phase) per build and channel, which
# makes it the browser-side counterpart to crux and rum_archive.
#
# There is no bulk download and no listing endpoint, so the loader enumerates the metric universe
# itself from Mozilla's probe-info service and asks GLAM about each one. Most answers are empty:
# GLAM aggregates what it can make a distribution of, while the metric universe is every Glean
# metric the products declare, events and strings included. glam_requests remembers the empty
# answers precisely so a rerun does not ask again.
#
# Legacy desktop telemetry is gone. GLAM's own dictionary still lists 6,537 pre-Glean probes, and
# every one of them now answers "no documents found" - Firefox migrated to Glean and GLAM stopped
# serving the old `firefox` product. Verified against gc_ms, a11y_consumers, http_pageload_is_ssl
# and content_paint_time across both aggregation levels and all channels.

GLAM_API="${GLAM_API:-https://glam.telemetry.mozilla.org/api/v1}"
PROBEINFO="${PROBEINFO:-https://probeinfo.telemetry.mozilla.org}"
GLAM_CHANNELS="${GLAM_CHANNELS:-nightly beta release}"
# product:glean repositories whose metrics that product can report. gecko is shared - it is where
# the pageload and GC metrics live, and neither firefox-desktop nor fenix declares them.
GLAM_PRODUCTS="${GLAM_PRODUCTS:-fog:firefox-desktop,gecko fenix:fenix,gecko}"
# Metrics per request batch. The unit of work has to be bigger than the unit of insert: ~46,000
# (product, channel, metric) combinations at one INSERT each would make 46,000 parts.
GLAM_BATCH="${GLAM_BATCH:-100}"

# glam_metrics_for <product> - every metric name that product might report, in GLAM's form
# (Glean's dots flattened to underscores), one per line, deduplicated.
glam_metrics_for() {
    local product="$1" spec repos repo f
    for spec in $GLAM_PRODUCTS; do
        [ "${spec%%:*}" = "$product" ] && repos="${spec##*:}"
    done
    [ -n "${repos:-}" ] || die "unknown product: $product"
    for repo in ${repos//,/ }; do
        f="$WORK_DIR/metrics-$repo.json"
        [ -s "$f" ] || curl -sS --fail --max-time 300 "$PROBEINFO/glean/$repo/metrics" -o "$f" \
            || die "could not fetch the $repo metric list"
        python3 -c "
import json, sys
for k in json.load(open('$f')): print(k.replace('.', '_'))"
    done | sort -u
}

# glam_load_batch <product> <channel> <metrics file> <first> <count>
# One batch: fetch each metric, stream every row into a single INSERT, then record what each
# metric returned - including the zeros.
glam_load_batch() {
    local product="$1" channel="$2" list="$3" first="$4" count="$5"
    local batch led rows
    mapfile -t batch < <(tail -n +"$first" "$list" | head -n "$count")
    [ ${#batch[@]} -gt 0 ] || return 0
    led="$WORK_DIR/ledger-$product-$channel-$first.tsv"

    # stdout is rows, stderr is the per-metric ledger. Buffered to a file rather than piped
    # straight in, because a batch where GLAM has nothing for any of its metrics is the common
    # case here, not a failure - and an empty stream makes the client exit with NO_DATA_TO_INSERT.
    local data="$WORK_DIR/rows-$product-$channel-$first.jsonl"
    if ! python3 "$DATASET_DIR/fetch.py" "$product" "$channel" "${batch[@]}" > "$data" 2>"$led"; then
        warn "$product/$channel batch at $first: fetch failed"
        rm -f "$led" "$data"; return 1
    fi
    if [ -s "$data" ]; then
        if ! ch --query "INSERT INTO \`$DB\`.glam_metrics FORMAT JSONEachRow" < "$data"; then
            warn "$product/$channel batch at $first: insert failed"
            rm -f "$led" "$data"; return 1
        fi
    fi
    rm -f "$data"

    # -1 marks a metric whose request failed outright; leaving it out of the ledger is what makes
    # the next run retry it rather than treat it as a known-empty.
    rows=$(awk -F'\t' '$2 >= 0 {print}' "$led" | wc -l)
    awk -F'\t' -v p="$product" -v c="$channel" '$2 >= 0 {printf "%s\t%s\t%s\t%s\n", p, c, $1, $2}' "$led" \
        | ch --query "INSERT INTO \`$DB\`.glam_requests (product, channel, metric, rows_loaded) FORMAT TSV"
    log "$product/$channel $first..$((first + count - 1)): $rows metrics, $(awk -F'\t' '$2 > 0' "$led" | wc -l) with data, $(awk -F'\t' '{s+=$2>0?$2:0} END {print s+0}' "$led") rows"
    rm -f "$led"
}
