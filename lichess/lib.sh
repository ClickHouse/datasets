# lichess: every rated game played on lichess.org since January 2013, with moves, clocks and
# evaluations.
#
# https://database.lichess.org/ - CC0, which is to say no conditions at all.
#
# 165 monthly PGN files, 2.6 TB compressed and about 18 TB unpacked, roughly eight billion
# games. That is the whole of it; there is no sampling here and no subset.
#
# The shape of the job is set by one number: lichess's file server gives this host about
# 800 KB/s on a connection and refuses more than about five, so the download is 4 MB/s and the
# backfill takes something like a week of wall clock. Everything downstream is faster than
# that by two orders of magnitude - pgn2tsv runs at 212 MB/s - so the loader does one month at
# a time, in order, and makes no attempt to parallelise. Running more months at once would not
# go faster, because the limit is at their end, and it would be rude.
#
# The torrents lichess also publishes were measured at 1.1 MB/s with two seeders, which is
# slower than their own HTTP, so this uses HTTP.
#
# Resuming needs no ledger. Months are loaded oldest first and appended, so the next month to
# fetch is the one after max(started_at) - which is also why the parts always append to the end
# of the sort key instead of interleaving.

LICHESS_BASE="${LICHESS_BASE:-https://database.lichess.org/standard}"
LICHESS_FIRST_MONTH="${LICHESS_FIRST_MONTH:-2013-01}"
# Connections for one file. Five is where their server starts refusing; four leaves it room.
LICHESS_CONNS="${LICHESS_CONNS:-4}"
LICHESS_UA="${LICHESS_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

lichess_url() { echo "$LICHESS_BASE/lichess_db_standard_rated_$1.pgn.zst"; }

# lichess_next_month -> the month to load, as YYYY-MM, or empty when the archive is exhausted.
#
# Lichess publishes a month a few days after it ends, so the last month worth asking for is the
# one before the current one; a 404 is still handled, because "a few days" is not a promise.
lichess_next_month() {
    local have last
    have="$(ch_query "SELECT if(count() = 0, '', formatDateTime(toStartOfMonth(max(started_at)) + INTERVAL 1 MONTH, '%Y-%m')) FROM \`$DB\`.lichess_games")"
    [ -n "$have" ] || have="$LICHESS_FIRST_MONTH"
    last="$(sql_scalar "formatDateTime(toStartOfMonth(today()) - INTERVAL 1 MONTH, '%Y-%m')")"
    [ "$have" \> "$last" ] && return 0
    echo "$have"
}

# lichess_build - compiles pgn2tsv into the work directory if it is not already there.
lichess_build() {
    local bin="$WORK_DIR/pgn2tsv" src="$DATASET_DIR/pgn2tsv.c"
    if [ ! -x "$bin" ] || [ "$src" -nt "$bin" ]; then
        mkdir -p "$WORK_DIR"
        gcc -O2 -o "$bin" "$src" || die "could not compile pgn2tsv"
        log "compiled pgn2tsv"
    fi
    echo "$bin"
}

# lichess_fetch <YYYY-MM> - downloads the month if it is not already here, and checks the size
# against what the server said. Returns 2 when the month is not published, which is how the
# backfill knows it has reached the end, and 1 when it is published and could not be fetched.
#
# The two used to be one status. On 2026-12-08 the server slowed below --lowest-speed-limit at
# 88% of November, aria2 gave up, and the run logged "not published yet" and exited 0; the next
# attempt was a month away.
lichess_fetch() {
    local month="$1" url zst want code attempt
    url="$(lichess_url "$month")"; zst="$WORK_DIR/$month.pgn.zst"
    mkdir -p "$WORK_DIR"
    read -r code want < <(curl -sSIL --max-time 60 --retry 5 --retry-delay 30 -A "$LICHESS_UA" \
        -o /dev/null -w '%{http_code} %header{content-length}\n' "$url") || true
    [ "$code" != 404 ] || return 2
    [ "$code" = 200 ] && [[ "$want" =~ ^[0-9]+$ ]] || { warn "$month: the server answered ${code:-nothing}"; return 1; }
    if [ -s "$zst" ] && [ ! -f "$zst.aria2" ] && [ "$(stat -c %s "$zst")" = "$want" ]; then
        return 0
    fi
    # aria2 does not retry a connection it dropped for being slow, so that is done here.
    for attempt in $(seq 1 20); do
        lichess_aria2 "$url" "$zst" && break
        warn "$month: download attempt $attempt stopped; resuming"
        sleep 120
    done
    [ "$(stat -c %s "$zst" 2>/dev/null)" = "$want" ] && [ ! -f "$zst.aria2" ]
}

lichess_aria2() { # <url> <file>
    aria2c -x "$LICHESS_CONNS" -s "$LICHESS_CONNS" -k 50M --continue=true --max-tries=20 \
           --retry-wait=15 --timeout=60 --connect-timeout=30 --lowest-speed-limit=50K \
           --console-log-level=error --file-allocation=none --summary-interval=0 \
           --allow-overwrite=false -U "$LICHESS_UA" \
           -d "$(dirname "$2")" -o "$(basename "$2")" "$1"
}

# lichess_load <YYYY-MM> - parse the downloaded month and append it. Leaves nothing behind.
lichess_load() {
    local month="$1" zst bin stage n before after
    zst="$WORK_DIR/$month.pgn.zst"
    bin="$(lichess_build)"
    [ -s "$zst" ] || die "$month: nothing downloaded"

    # Straight from zstd through the parser into the staging table: 27 GB of PGN never lands
    # on this disk, and at 4 MB/s of download the parse is free.
    stage="$(create_staging lichess_games "lichess_games_staging")"
    log "$month: parsing and loading $(du -h "$zst" | cut -f1)"
    if ! zstd -dc --long=31 "$zst" | "$bin" \
         | ch --max_insert_block_size=100000 \
              --query "INSERT INTO \`$DB\`.\`$stage\` FORMAT TSV"; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"
        die "$month: the load failed"
    fi
    n="$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\`")"
    [ "${n:-0}" -gt 0 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; die "$month: parsed no games"; }

    # Lichess files a game under the month it *ended* in, and the PGN records when it
    # started, so a month legitimately contains a tail of games that began earlier - 135 of
    # January 2013's 121,332 started on the evening of 31 December, and a correspondence game
    # can start a year before it ends. What cannot happen is a game dated after the month, and
    # the bulk of a month must still be in it; either failing means the parser lost the header.
    local late inside
    late="$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\`
                      WHERE started_at >= toDate('$month-01') + INTERVAL 1 MONTH")"
    inside="$(ch_query "SELECT countIf(toYYYYMM(started_at) = toYYYYMM(toDate('$month-01'))) * 100 / count()
                        FROM \`$DB\`.\`$stage\`")"
    if [ "${late:-0}" -gt 0 ] || [ "${inside%%.*}" -lt 90 ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"
        die "$month: $late games dated after the month, only ${inside}% inside it"
    fi

    before="$(table_rows lichess_games)"
    append_from_staging lichess_games "$stage"
    after="$(table_rows lichess_games)"
    rm -f "$zst"
    log "$month: $(printf "%'d" "$n") games, $(printf "%'d" "$after") in total"
}

# lichess_backfill [<limit>] - loads months until the archive runs out, or <limit> of them.
#
# The next month is fetched in the background while the current one is parsed and loaded. The
# two halves are of the same order - two hours to download a recent month at the 4 MB/s their
# server gives, an hour to parse and insert it - so overlapping them is the difference between
# a twelve-day backfill and an eight-day one. Nothing is shared between the two: the prefetch
# only writes its own file.
lichess_backfill() {
    local limit="${1:-0}" done_count=0 month next last pid= rc
    month="$(lichess_next_month)"
    last="$(sql_scalar "formatDateTime(toStartOfMonth(today()) - INTERVAL 1 MONTH, '%Y-%m')")"
    while [ -n "$month" ]; do
        [ -n "$pid" ] && { wait "$pid" 2>/dev/null || true; pid=; }
        rc=0; lichess_fetch "$month" || rc=$?
        [ "$rc" != 2 ] || { log "$month is not published yet"; break; }
        [ "$rc" = 0 ] || die "$month is published but could not be downloaded"

        next="$(sql_scalar "formatDateTime(toDate('$month-01') + INTERVAL 1 MONTH, '%Y-%m')")"
        if [ "$next" \< "$last" ] || [ "$next" = "$last" ]; then
            lichess_fetch "$next" >/dev/null 2>&1 &
            pid=$!
        fi

        lichess_load "$month"
        done_count=$((done_count + 1))
        if [ "$limit" -gt 0 ] && [ "$done_count" -ge "$limit" ]; then
            # The prefetch is abandoned, not waited for; its part file resumes next run.
            [ -n "$pid" ] && { pkill -P "$pid" 2>/dev/null || true; kill "$pid" 2>/dev/null || true; }
            break
        fi
        month="$next"
        [ "$month" \> "$last" ] && break
    done
    log "loaded $done_count month(s)"
}
