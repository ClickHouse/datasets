# IEX historical market data. https://iextrading.com/trading/market-data/
#
# IEX publishes its complete historical market data as the raw multicast capture - the same
# packets its members received - and its terms permit redistribution with attribution. That
# combination is rare and is the reason this dataset exists: NASDAQ ITCH and NYSE TAQ are both
# commercial products whose free "samples" are there so a buyer can test a parser before paying.
#
# Attribution is a condition of use and must travel with the data:
#
#   Data provided for free by IEX. By accessing or using IEX Historical Data, you agree to the
#   IEX Historical Data Terms of Use.
#   https://www.iex.io/products/market-data-connectivity/hist-terms
#
# It is in every table's comment and in the README, which is where a reader of the published
# tables will look.
#
# What is loaded. Trades and session events from the TOPS feed, every trading day from
# 2016-12-12. About five billion trades and seventy million events.
#
# What is not. Quote updates. There are roughly twenty-five per trade and about two hundred and
# SEVENTY BILLION over the published history - measured, not guessed: 18.0 M on 2016-12-12 from a
# 672 MB capture, 10.5 M on 2020-01-02, and the daily file has grown from 0.67 GB to 14.6 GB
# since. The parser will emit them for a date range with --quotes if someone wants a window of
# top-of-book, and the count is recorded per day in iex_days so that what was passed over is on
# the record rather than merely absent.
#
# Also not loaded: the DEEP (full depth of book), DPLS and DPLC feeds, which are another 15 TB
# between them.
#
# One venue, not the market. IEX executes a low single-digit percentage of US equity volume. This
# is a representative sample of the tape - the same securities under the same rules - but a
# volume figure from it is IEX's volume. The consolidated tape is SIP data and is not free.

IEX_HIST_API="${IEX_HIST_API:-https://iextrading.com/api/1.0/hist}"
IEX_JOBS="${IEX_JOBS:-4}"
IEX_FEED="${IEX_FEED:-TOPS}"

# The captures outlived their index.
#
# `https://iextrading.com/api/1.0/hist` has returned 403 from nginx since some time between
# 2026-10-17 and 2026-11-14, for every user agent and for `api.iextrading.com` too, while the
# marketing page beside it still serves 200. The files it indexed are all still there and still
# public: `storage.googleapis.com/iex/data/feeds/<YYYYMMDD>/<YYYYMMDD>_IEXTP1_TOPS1.6.pcap.gz`
# answered 206 for every trading day probed up to 2026-11-13. The bucket refuses to be listed
# (`storage.objects.list` denied to anonymous callers), so there is no enumerating it - but the
# name is a pure function of the date, and a HEAD says whether a day exists and how big it is.
#
# So: the index when it can be had, and construction when it cannot. The index is still the
# better source where it works, because it carries the feed versions and it is the only way to
# know about the TOPS 1.5/1.6 overlap of late 2017.
IEX_DIRECT_BASE="${IEX_DIRECT_BASE:-https://storage.googleapis.com/iex/data/feeds}"
IEX_DIRECT_VERSION="${IEX_DIRECT_VERSION:-1.6}"

# iex_direct_url <YYYYMMDD> - where that day's capture would be if it exists.
iex_direct_url() {
    printf '%s/%s/%s_IEXTP1_%s%s.pcap.gz' \
        "$IEX_DIRECT_BASE" "$1" "$1" "$IEX_FEED" "$IEX_DIRECT_VERSION"
}

# iex_direct_size <YYYYMMDD> - the capture's size in bytes, or nothing if there is no such day.
iex_direct_size() {
    curl -sSI --max-time 120 "$(iex_direct_url "$1")" 2>/dev/null \
        | sed -n -E 's/^[Cc]ontent-[Ll]ength: *([0-9]+).*/\1/p' | tail -1
}

# iex_index <dest> - the published index of every day and feed, 1.4 MB of JSON.
#
# Refetched when it is a day old, because a cached copy that is never refreshed is a dataset
# that stops: this read `[ -s "$dest" ] ||` and kept answering from a hist.json written on
# 2026-10-17 for as long as the working directory survived. A failed refetch is not fatal when
# there is a cached copy - that is the 403 case, and iex_days_available fills in past the end
# of the cache by construction.
iex_index() {
    local dest="$1" checked="$1.checked"
    # The age gate is on a marker beside the file, not on the file. iex_entry calls this once
    # per day loaded, so gating on hist.json's own mtime means a failed refresh is retried -
    # and warned about - for every day in the run: twenty 403s and twenty identical lines in
    # the log. The marker is touched whether the refresh worked or not, so one attempt a day
    # is all that happens, and hist.json keeps the mtime that says how old the data in it is.
    if [ ! -s "$dest" ] || [ ! -e "$checked" ] || [ -n "$(find "$checked" -mmin +1440 2>/dev/null)" ]; then
        touch "$checked"
        if ! FETCH_FORCE=1 fetch "$IEX_HIST_API" "$dest" 2>/dev/null; then
            [ -s "$dest" ] || { warn "the IEX history index could not be read and there is no cached copy"; return 1; }
            warn "the IEX history index could not be refreshed; using the cached copy of $(date -u -r "$dest" +%Y-%m-%d)"
        fi
    fi
    echo "$dest"
}

# iex_days_available - every date with a TOPS capture, oldest first: what the index lists, then
# everything after the end of the index that a HEAD can find. Weekdays only - the market is not
# open at the weekend and probing Saturdays is two requests a week spent on 404s.
iex_days_available() {
    local idx last d today_ymd
    : > "$WORK_DIR/days.txt"
    if idx="$(iex_index "$WORK_DIR/hist.json")"; then
        python3 -c "
import json, sys
d = json.load(open(sys.argv[1]))
feed = sys.argv[2]
for day in sorted(d):
    for e in d[day]:
        if e.get('feed') == feed:
            print(day)
            break
" "$idx" "$IEX_FEED" > "$WORK_DIR/days.txt"
    fi
    last="$(tail -1 "$WORK_DIR/days.txt")"
    cat "$WORK_DIR/days.txt"
    # With neither index nor cache - a fresh working directory while the API is still 403 -
    # the ledger is the floor. It knows the last day that loaded, which is all the probe needs.
    if [ -z "$last" ]; then
        last="$(ch_query "SELECT ifNull(max(formatDateTime(date, '%Y%m%d')), '')
                          FROM \`$DB\`.iex_days WHERE feed = '$IEX_FEED'" 2>/dev/null || true)"
        [ -n "$last" ] || { warn "no index, no cached index and nothing in iex_days: cannot tell which days exist"; return 1; }
        log "the index is unavailable; probing forward from the last day in iex_days, $last"
    fi

    today_ymd="$(date -u +%Y%m%d)"
    d="$(date -u -d "$last + 1 day" +%Y%m%d)"
    while [ "$d" -lt "$today_ymd" ]; do
        case "$(date -u -d "$d" +%u)" in
            6|7) ;;
            *) [ -z "$(iex_direct_size "$d")" ] || echo "$d" ;;
        esac
        d="$(date -u -d "$d + 1 day" +%Y%m%d)"
    done
}

# iex_entry <date> - 'link<TAB>version<TAB>size' for that day's capture.
#
# The biggest entry for the feed, not the first. A day can list the same feed twice, because
# IEX published both versions through the TOPS 1.5 -> 1.6 changeover in late 2017 - and the 1.5
# file for those days is a stub of about 245 bytes while the 1.6 file is the real capture:
#
#   20171101  TOPS 1.5            247 bytes
#   20171101  TOPS 1.6    619,412,948 bytes
#
# Taking the first match took the stub, which parses cleanly to nothing, so twenty trading days
# of November 2017 were recorded with zero quotes, zero trades and zero events and nothing
# complained. Size is the unambiguous discriminator here - three orders of magnitude apart.
iex_entry() {
    local idx; idx="$(iex_index "$WORK_DIR/hist.json")" || idx=/dev/null
    [ -s "$idx" ] || { iex_entry_direct "$1"; return; }
    local from_index
    from_index="$(python3 -c "
import json, sys
d = json.load(open(sys.argv[1]))
best = None
for e in d.get(sys.argv[2], []):
    if e.get('feed') != sys.argv[3]:
        continue
    if best is None or int(e.get('size', 0)) > int(best.get('size', 0)):
        best = e
if best is not None:
    print('%s\t%s\t%s' % (best['link'], best.get('version', ''), best.get('size', 0)))
" "$idx" "$1" "$IEX_FEED")"
    if [ -n "$from_index" ]; then
        printf '%s\n' "$from_index"
    else
        iex_entry_direct "$1"
    fi
}

# iex_entry_direct <YYYYMMDD> - the same three fields for a day the index does not know about.
iex_entry_direct() {
    local size; size="$(iex_direct_size "$1")"
    [ -n "$size" ] || return 0
    printf '%s\t%s\t%s\n' "$(iex_direct_url "$1")" "$IEX_DIRECT_VERSION" "$size"
}

# iex_note <date> <version> <bytes> <quotes> <trades> <trades_loaded> <events> <events_loaded> <dups>
iex_note() {
    ch_query "INSERT INTO \`$DB\`.iex_days
              (date, feed, version, bytes, quote_updates, trades, trades_loaded, events,
               events_loaded, duplicate_segments)
              VALUES (toDate('$1'), '$IEX_FEED', '$2', $3, $4, $5, $6, $7, $8, $9)" >/dev/null
}

# There is no staging-and-swap here. No table in this collection is partitioned, so there is no
# partition to replace: a day's insert appends, and a failed one undoes its own parts by name -
# the same arrangement rbn uses.

# iex_load_day <YYYYMMDD>
# One capture: fetched, parsed, inserted, recorded. The gzip and the TSVs are deleted as soon as
# they are consumed, because at fourteen gigabytes a day four workers would otherwise fill the
# disk inside an hour.
iex_load_day() {
    local day="$1"
    local entry link version bytes
    entry="$(iex_entry "$day")"
    [ -n "$entry" ] || { warn "$day: the index lists no $IEX_FEED capture"; return 1; }
    link="$(cut -f1 <<<"$entry")"
    version="$(cut -f2 <<<"$entry")"
    bytes="$(cut -f3 <<<"$entry")"

    local gz="$WORK_DIR/$day.pcap.gz"
    local base="$WORK_DIR/$day"
    rm -f "$base".*.tsv
    if ! FETCH_FORCE=1 fetch "$link" "$gz" 2>/dev/null; then
        warn "$day: could not be downloaded"; rm -f "$gz"; return 1
    fi

    local stats="$WORK_DIR/$day.stats"
    if ! python3 "$DATASET_DIR/parse.py" "$day" "$IEX_FEED" "$gz" 2> "$stats"; then
        warn "$day: the parser failed: $(tail -2 "$stats" | tr '\n' ' ')"
        rm -f "$gz" "$base".*.tsv "$stats"; return 1
    fi
    rm -f "$gz"

    local quotes trades events dups
    quotes="$(sed -n 's/.*quotes=\([0-9]*\).*/\1/p' "$stats" | tail -1)"
    trades="$(sed -n 's/.*trades=\([0-9]*\).*/\1/p' "$stats" | tail -1)"
    events="$(sed -n 's/.*other=\([0-9]*\).*/\1/p' "$stats" | tail -1)"
    dups="$(sed -n 's/.*duplicate_segments=\([0-9]*\).*/\1/p' "$stats" | tail -1)"
    rm -f "$stats"

    # A trading day with no trades at all is a half day that did not happen, a holiday the index
    # listed anyway, or a parser that has stopped understanding the format. Recorded, not loaded.
    if [ "${trades:-0}" = 0 ]; then
        log "$day: the capture holds no trades"
        iex_note "$day" "$version" "$bytes" "${quotes:-0}" 0 0 "${events:-0}" 0 "${dups:-0}"
        rm -f "$base".*.tsv; return 0
    fi

    local tq="iex-t-$day-$(date -u +%s)" eq="iex-e-$day-$(date -u +%s)"
    local tloaded=0 eloaded=0
    if ! ch --query_id "$tq" --query \
            "INSERT INTO \`$DB\`.iex_trades (date, time, symbol, size, price, trade_id, flags) FORMAT TSV" \
            < "$base.trades.tsv"; then
        warn "$day: the trade insert failed"
        drop_parts_of iex_trades "$tq"
        rm -f "$base".*.tsv; return 1
    fi
    tloaded="$(inserted_rows "$tq")"
    if [ -s "$base.other.tsv" ]; then
        if ! ch --query_id "$eq" --query \
                "INSERT INTO \`$DB\`.iex_events (date, time, symbol, kind, payload) FORMAT TSV" \
                < "$base.other.tsv"; then
            warn "$day: the event insert failed"
            drop_parts_of iex_trades "$tq"; drop_parts_of iex_events "$eq"
            rm -f "$base".*.tsv; return 1
        fi
        eloaded="$(inserted_rows "$eq")"
    fi
    rm -f "$base".*.tsv

    # The parser's count against the table's. They are two counts of the same messages taken from
    # different places, and the failure they catch is the quiet one: an insert that returned
    # having written some of its input.
    if [ "${tloaded:-0}" != "${trades:-0}" ]; then
        warn "$day: $tloaded of $trades trades reached the table; undoing"
        drop_parts_of iex_trades "$tq"; drop_parts_of iex_events "$eq"
        return 1
    fi
    iex_note "$day" "$version" "$bytes" "${quotes:-0}" "${trades:-0}" "${tloaded:-0}" \
             "${events:-0}" "${eloaded:-0}" "${dups:-0}"
    log "$day: $(printf "%'d" "${trades:-0}") trades, $(printf "%'d" "${events:-0}") events, $(printf "%'d" "${quotes:-0}") quotes counted"
}
