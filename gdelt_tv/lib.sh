# GDELT Television News Ngram 2.0: https://blog.gdeltproject.org/announcing-the-television-news-ngram-2-0-dataset/
#
# Word and phrase counts from the closed captions of the Internet Archive's TV News Archive, one
# set of five files per programme (1-grams to 5-grams), with a daily inventory listing them:
#
#   https://data.gdeltproject.org/gdeltv3/iatv/ngramsv2/YYYYMMDD.txt
#   https://data.gdeltproject.org/gdeltv3/iatv/ngramsv2/<STATION>_<YYYYMMDD>_<HHMMSS>[_<Show>].<n>gram.v2.txt.gz
#
# Measured 2026-11-28 by fetching every inventory from 2008-01-01 to 2026-11-28: 5,605 days have
# one, from 2009-06-04 to 2024-10-10, with three holes (2010-02-21, 2010-02-22, 2010-03-19); every
# other day is 404. 9,244,233 files in all, five per programme without exception. The archive
# stopped in the second week of October 2024 - the last day lists only 95 files, against about
# 2,500 on a normal 2024 day - which is when the Internet Archive was breached and took its
# services down. It has not resumed. The update script asks for new days once a week in case it
# does; nothing else changes.
#
# A day is the unit of work: 100 to 500 programmes, 500 to 2,500 small gzipped files (2-22 KB
# each), 0.4 to 7.3 million rows, one INSERT. That is large enough that 9 million files do not
# become 9 million inserts and small enough to redo from scratch after an interruption.
#
# The inventory format is not uniform, which is why it is parsed strictly. 3,973 of the 5,605
# inventories list themselves on their first line and the rest do not; the programme files of
# 2009-2010 have no show name in the file name (CSPAN2_20090701_000000.1gram.v2.txt.gz); and one
# file in the whole archive has seven digits of time (KQED_20161020_0237000_...). Anything that is
# neither the inventory itself nor an n-gram file stops the load rather than being skipped.

GDELT_TV_BASE="${GDELT_TV_BASE:-https://data.gdeltproject.org/gdeltv3/iatv/ngramsv2}"
# The first inventory is 2009-06-04; three days of margin, so that a day GDELT backfills before
# it would still be asked for.
GDELT_TV_FROM="${GDELT_TV_FROM:-20090601}"
# Concurrent downloads within one day. The files are 2-22 KB, so this is bounded by round trips,
# not bandwidth: 8 connections fetched the 2,455 files of 2024-10-02 (50 MB) in 67 seconds.
GDELT_TV_FETCH_JOBS="${GDELT_TV_FETCH_JOBS:-8}"
GDELT_TV_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"
# --fail so that an error page never becomes a file; --retry covers 408/429/5xx and timeouts.
# No --retry-all-errors: a 404 is an answer, and retrying a 403 is five more requests at the
# moment the server said no.
GDELT_TV_CURL=(curl -sS --fail -L -A "$GDELT_TV_UA" --retry 4 --retry-delay 5 --connect-timeout 30 --max-time 300)

# The marker that stops every worker. See loaders-burn-queue-on-block: a source that starts
# refusing must stop the run, not turn each remaining day into a warning.
gdelt_tv_blocked_marker() { echo "$WORK_DIR/blocked"; }
gdelt_tv_block() {
    echo "$*" >> "$(gdelt_tv_blocked_marker)"
    warn "stopping the load: $*"
}
# gdelt_tv_fatal - a bug or a format change rather than a bad day: stop every worker, not just
# this one. A plain `die` in a worker ends that worker and xargs carries on with the next day.
gdelt_tv_fatal() { gdelt_tv_block "$*"; exit 1; }

# gdelt_tv_inventory <YYYYMMDD> <out file> -> the HTTP status of the inventory (200, 404, ...),
# or "format" for an inventory that lists something unexpected. The file holds the n-gram file
# names, one per line, and nothing else. It reports rather than dies because it runs in a command
# substitution, where `die` would end only the subshell.
gdelt_tv_inventory() {
    local day="$1" out="$2" code
    code="$("${GDELT_TV_CURL[@]}" -o "$out.raw" -w '%{http_code}' "$GDELT_TV_BASE/$day.txt" 2>/dev/null)" || true
    code="${code:-000}"
    if [ "$code" = 200 ]; then
        # Strip the URL down to the file name, drop the inventory's own line, and refuse anything
        # else that is not an n-gram file. The station is letters, digits and hyphens; the time
        # is six digits except in the one seven-digit file noted above; the show name is optional
        # and may contain anything but a slash.
        sed -E 's#\r$##; s#^https?://data\.gdeltproject\.org/gdeltv3/iatv/ngramsv2/##' "$out.raw" \
            | grep -v -x -e "$day.txt" -e '' > "$out.names" || true
        if grep -q -v -E '^[A-Za-z0-9-]+_[0-9]{8}_[0-9]{6,7}(_[^/]*)?\.[1-5]gram\.v2\.txt\.gz$' "$out.names"; then
            warn "$day: the inventory lists something that is not an n-gram file: $(grep -v -E '^[A-Za-z0-9-]+_[0-9]{8}_[0-9]{6,7}(_[^/]*)?\.[1-5]gram\.v2\.txt\.gz$' "$out.names" | head -3 | tr '\n' ' ')"
            echo format; return 0
        fi
        sort -u "$out.names" > "$out"
        rm -f "$out.raw" "$out.names"
    else
        rm -f "$out.raw"
    fi
    echo "$code"
}

# gdelt_tv_download <dir> <names file>
# Fetches every listed file into <dir> and prints the HTTP status of each failure, one per line.
# Files are written by curl only on success (--fail); a transfer that broke midway is caught by
# the gzip test in the caller, not trusted because it exists.
gdelt_tv_download() {
    local dir="$1" names="$2"
    sed "s#^#$GDELT_TV_BASE/#" "$names" \
        | xargs -P "$GDELT_TV_FETCH_JOBS" -n 25 \
            "${GDELT_TV_CURL[@]}" --remote-name-all --output-dir "$dir" -w '%{http_code}\n' 2>/dev/null \
        | grep -v -x 200 || true
}

# The projection, for clickhouse-local over one day's files.
#
# TSVRaw, not TSV: the captions contain backslashes (2024-10-02 has "clarifying\and"), and TSV
# would read "\a" as an escape and change the n-gram. The n-grams themselves never contain a tab.
# Every column is read as a String and converted here, so that nothing depends on inference.
#
# n and the programme's start come from the file name: the rows do not carry them. The start is
# stored as show_offset, seconds before the block, and gdelt_tv_ngrams.show_start is an ALIAS that
# adds it back: measured on ten days of 2024, 41 MiB against 104 MiB for the DateTime. The file name's station is
# not used for `station` - the archive records the West Coast feeds as CNNW, FOXNEWSW and MSNBCW,
# and GDELT's rows (and its TV API) call them CNN, FOXNEWS and MSNBC. gdelt_tv_shows keeps both.
#
# The ORDER BY makes the output identical on every run, which is what lets the insert's
# deduplication token recognise a repeat (see gdelt_tv_load_day). It covers every column, so rows
# that tie are identical and their order does not matter.
GDELT_TV_STRUCTURE='c1 String, c2 String, c3 String, c4 String, c5 String, c6 String'
gdelt_tv_select_ngrams() {
    local glob="$1"
    cat <<SQL
SELECT
    toUInt8(extract(_file, '\\.([1-5])gram\\.v2\\.txt\\.gz\$')) AS n,
    c4 AS ngram,
    c2 AS station,
    parseDateTime(concat(c1, c3), '%Y%m%d%H%i', 'UTC') AS time,
    toUInt32(c5) AS count,
    c6 AS show,
    toInt32(dateDiff('second', parseDateTime(extract(_file, '_([0-9]{8}_[0-9]{6})'), '%Y%m%d_%H%i%s', 'UTC'), time)) AS show_offset
FROM file('$glob', TSVRaw, '$GDELT_TV_STRUCTURE')
ORDER BY n, ngram, station, time, show_offset, show, count
SQL
}

# One row per programme. identifier is the file name without the n-gram suffix, which is the
# programme's identifier in the TV News Archive (archive.org/details/<identifier>).
gdelt_tv_select_shows() {
    local glob="$1" day="$2"
    cat <<SQL
SELECT
    replaceRegexpOne(_file, '\\.[1-5]gram\\.v2\\.txt\\.gz\$', '') AS identifier,
    extract(identifier, '^([A-Za-z0-9-]+)_') AS archive_station,
    any(c2) AS station,
    parseDateTime(extract(identifier, '_([0-9]{8}_[0-9]{6})'), '%Y%m%d_%H%i%s', 'UTC') AS show_start,
    any(c6) AS show,
    toDate('$day') AS day,
    min(parseDateTime(concat(c1, c3), '%Y%m%d%H%i', 'UTC')) AS first_block,
    max(parseDateTime(concat(c1, c3), '%Y%m%d%H%i', 'UTC')) AS last_block,
    toUInt16(uniqExact(concat(c1, c3))) AS blocks,
    toUInt8(uniqExact(_file)) AS ngram_files,
    count() AS rows,
    sumIf(toUInt64(c5), endsWith(_file, '.1gram.v2.txt.gz')) AS words
FROM file('$glob', TSVRaw, '$GDELT_TV_STRUCTURE')
GROUP BY identifier
ORDER BY identifier
SQL
}

# The settings that make one day one block, and so one part.
#
# The server squashes the Native stream from clickhouse-local into blocks of
# min_insert_block_size_rows / _bytes, and each block becomes a part with its own deduplication
# hash. Thresholds far above any day (the largest is about 8 million rows) put the whole day in
# a single block, so the insert is all-or-nothing by construction and a retry is recognised by
# its token as a whole. Measured on the writer, see the README for the memory this takes.
GDELT_TV_INSERT_ARGS=(--min_insert_block_size_rows 1000000000 --min_insert_block_size_bytes 100000000000
                      --max_memory_usage 8000000000)

# gdelt_tv_prepare - once per run, idempotent. Gives the two data tables a deduplication window
# larger than the number of days in the archive, so that a day's token is remembered for good.
# This is a writer-side setting: the .sql files readers attach do not carry it and do not need it.
gdelt_tv_prepare() {
    local t
    for t in gdelt_tv_ngrams gdelt_tv_shows; do
        ch_query "ALTER TABLE \`$DB\`.\`$t\` MODIFY SETTING non_replicated_deduplication_window = 20000"
    done
}

# gdelt_tv_load_day <YYYYMMDD>
#
# Inventory, every file, a gzip test of every file, then two deduplicated inserts and the ledger
# row, in that order.
#
# Safe to kill anywhere. Before the inserts nothing has been written. Each insert is one block
# with a token naming the day and the table (insert_deduplication_token), and the table keeps the
# tokens of its last 20,000 blocks: a day whose insert committed and whose ledger row did not is
# loaded again on the next run, and the server recognises the token and writes nothing. The ledger
# is a ReplacingMergeTree on the day, so writing its row twice is harmless too. This is what
# protects against the duplication described in ledger-after-insert-duplicates, without
# drop_parts_of (which loses its race against merges) and without a staging table per day (5,600
# CREATE/MOVE/DROP cycles on R2, each slower than the insert itself).
#
# A day is recorded only when every file of its inventory arrived. A day with a missing file is
# not inserted at all, and the populate script fails at the end naming it; a permanently missing
# file can be accepted with GDELT_TV_ACCEPT_MISSING (see populate/run.sh), which records the day
# with files_loaded < files_listed so that the monitor still shows it.
gdelt_tv_load_day() {
    local day="$1" dir code listed got fails bad rows parts dup shows bytes qid token missing fixed present=0
    [ ! -e "$(gdelt_tv_blocked_marker)" ] && [ ! -e "$WORK_DIR/stop" ] || return 1
    dir="$WORK_DIR/day-$day"; rm -rf "$dir"; mkdir -p "$dir/files"

    code="$(gdelt_tv_inventory "$day" "$dir/inventory.txt")"
    case "$code" in
        200) ;;
        format) gdelt_tv_fatal "$day: the inventory format has changed" ;;
        404) rm -rf "$dir"; return 0 ;;   # no inventory: GDELT has nothing for this day
        403|429) gdelt_tv_block "$day: the inventory answered HTTP $code"; rm -rf "$dir"; return 1 ;;
        *) warn "$day: the inventory answered HTTP $code"; gdelt_tv_count_failure "$day"; rm -rf "$dir"; return 1 ;;
    esac
    listed="$(wc -l < "$dir/inventory.txt")"
    if [ "$listed" = 0 ]; then
        warn "$day: the inventory lists no files; not recording the day"
        rm -rf "$dir"; return 0
    fi

    fails="$(gdelt_tv_download "$dir/files" "$dir/inventory.txt")"
    if grep -q -x -E '403|429' <<<"$fails"; then
        gdelt_tv_block "$day: file downloads answered $(grep -x -E '403|429' <<<"$fails" | sort | uniq -c | tr -s ' \n' ' ')"
        rm -rf "$dir"; return 1
    fi

    # Whatever curl said, the files on disk decide. A file is there when it exists and is a
    # complete gzip stream; anything else is deleted and fetched once more.
    gdelt_tv_check_files "$dir"
    if [ -s "$dir/missing.txt" ]; then
        fails="$(gdelt_tv_download "$dir/files" "$dir/missing.txt")"
        gdelt_tv_check_files "$dir"
    fi
    got="$(find "$dir/files" -name '*.gz' | wc -l)"
    missing=0; [ ! -s "$dir/missing.txt" ] || missing="$(wc -l < "$dir/missing.txt")"
    if [ "$missing" -gt 0 ]; then
        # 404 for every missing file is the source's own gap, and only an explicit decision
        # records a day with it. Anything else is a transfer failure and counts towards the block.
        bad="$(grep -v -x 404 <<<"$fails" | grep -c . || true)"
        if [ "$bad" -gt 0 ] || [ -z "$fails" ]; then
            warn "$day: $missing of $listed files did not arrive (statuses: $(sort <<<"$fails" | uniq -c | tr -s ' \n' ' '))"
            gdelt_tv_count_failure "$day"; rm -rf "$dir"; return 1
        fi
        if ! tr ',' '\n' <<<"${GDELT_TV_ACCEPT_MISSING:-}" | grep -q -x "$day"; then
            warn "$day: $missing of $listed files are 404 at the source; not recording the day (GDELT_TV_ACCEPT_MISSING=$day to accept it): $(head -3 "$dir/missing.txt" | tr '\n' ' ')"
            cp "$dir/missing.txt" "$WORK_DIR/missing-$day.txt"
            rm -rf "$dir"; return 1
        fi
        warn "$day: accepting $missing missing files (404 at the source) by request"
    fi
    # Before the size, so that compressed_bytes is what was inserted; a rewritten file is a few
    # bytes off the published one, which the log line says.
    fixed="$(gdelt_tv_normalise_files "$dir")" \
        || { gdelt_tv_count_failure "$day"; rm -rf "$dir"; return 1; }
    bytes="$(du -sb "$dir/files" | cut -f1)"

    # The source count, from the same files the insert reads. This is the number the ledger
    # records and the monitor reconciles against the table; query_log's written_rows is not
    # usable for that here, because it cannot tell a repeated, deduplicated insert from a real one.
    rows="$(ch_local --query "SELECT count() FROM file('$dir/files/*.gz', TSVRaw, '$GDELT_TV_STRUCTURE')")" \
        || { warn "$day: could not read the files"; gdelt_tv_count_failure "$day"; rm -rf "$dir"; return 1; }
    [ "${rows:-0}" -gt 0 ] || gdelt_tv_fatal "$day: $got files and not one row in them - the format has changed or the read is broken"

    qid="gdelt_tv-ngrams-$day-$(date -u +%s)"
    token="gdelt_tv:ngrams:$day${GDELT_TV_TOKEN_SUFFIX:-}"
    # An array cannot be passed as a command prefix, hence the local.
    local CH_INSERT_ARGS=("${GDELT_TV_INSERT_ARGS[@]}" --insert_deduplicate 1 --insert_deduplication_token "$token")
    if ! INSERT_QUERY_ID="$qid" ch_insert_local gdelt_tv_ngrams "$(gdelt_tv_select_ngrams "$dir/files/*.gz")" \
            --max_threads 4; then
        warn "$day: the n-gram insert failed; the next run repeats it and the token keeps whatever committed from doubling"
        gdelt_tv_count_failure "$day"; rm -rf "$dir"; return 1
    fi
    # One part, or none if the token recognised the day. More than one means the day was split
    # into several blocks, and a token over several blocks only protects them if they come out
    # identical on every run - which the ORDER BY is meant to ensure but nothing here has tested
    # at scale. Stop rather than carry on. Two traps measured on 26.11: written_rows reports the
    # block's rows even when it was dropped as a duplicate, and part_log logs a NewPart for the
    # dropped block too, with error 389 "The part was deduplicated" - hence error = 0.
    ch_query "SYSTEM FLUSH LOGS" >/dev/null 2>&1 || true
    parts="$(ch_query "SELECT count() FROM system.part_log WHERE database = '$DB' AND table = 'gdelt_tv_ngrams'
                       AND query_id = '$qid' AND event_type = 'NewPart' AND error = 0")"
    dup="$(ch_query "SELECT ProfileEvents['DuplicatedInsertedBlocks'] FROM system.query_log
                     WHERE query_id = '$qid' AND type = 'QueryFinish' ORDER BY event_time DESC LIMIT 1")"
    [ "${parts:-0}" -le 1 ] || gdelt_tv_fatal "$day: the insert made $parts parts - the day was split into several blocks; check GDELT_TV_INSERT_ARGS before going on"
    if [ "${parts:-0}" = 0 ] && [ "${dup:-0}" = 0 ]; then
        # The server does not always say it dropped a duplicate: on 2026-12-01 the repeat of
        # 20090606, whose n-grams an earlier run had committed before dying ahead of the ledger
        # write, left neither a part_log entry nor DuplicatedInsertedBlocks. Ask the table instead.
        gdelt_tv_day_in_table "$day" "$dir" \
            || gdelt_tv_fatal "$day: the insert made no part, reported no duplicate, and the table does not hold the day - nothing explains where $rows rows went"
        present=1
    fi

    CH_INSERT_ARGS=(--insert_deduplicate 1 --insert_deduplication_token "gdelt_tv:shows:$day${GDELT_TV_TOKEN_SUFFIX:-}")
    if ! ch_insert_local gdelt_tv_shows "$(gdelt_tv_select_shows "$dir/files/*.gz" "$day")"; then
        warn "$day: the programme insert failed; the next run repeats the day"
        gdelt_tv_count_failure "$day"; rm -rf "$dir"; return 1
    fi
    # Programmes listed, from the inventory: gdelt_tv_shows can only see those whose files had rows.
    shows="$(sed -E 's/\.[1-5]gram\.v2\.txt\.gz$//' "$dir/inventory.txt" | sort -u | wc -l)"

    ch_query "INSERT INTO \`$DB\`.gdelt_tv_days (day, files_listed, files_loaded, shows, compressed_bytes, rows_loaded)
              VALUES (toDate('$day'), $listed, $got, $shows, $bytes, $rows)" >/dev/null
    : > "$WORK_DIR/consecutive_failures"
    rm -rf "$dir"
    log "$day: $got/$listed files, $shows programmes, $(printf "%'d" "$rows") rows$([ "${parts:-0}" = 0 ] && echo ' (already in the table; the token kept them from doubling)')$([ "$present" = 1 ] && echo ', confirmed by reading the table')$([ "${fixed:-0}" -gt 0 ] && echo ", $fixed file(s) with a trailing empty field repaired")"
}

# gdelt_tv_day_in_table <YYYYMMDD> <day dir> - true when gdelt_tv_ngrams holds exactly the day's rows
# of its most frequent 1-gram. The programmes of one inventory are those whose show_start falls on
# that UTC day, and (n, ngram) leads the sort key, so this reads a narrow range rather than the
# table. The n-gram travels as hex so that no quoting can change it.
gdelt_tv_day_in_table() {
    local day="$1" dir="$2" probe hex expected actual
    probe="$(ch_local --query "
        SELECT hex(c4), count() FROM file('$dir/files/*.1gram.v2.txt.gz', TSVRaw, '$GDELT_TV_STRUCTURE')
        GROUP BY c4 ORDER BY count() DESC, c4 LIMIT 1 FORMAT TSVRaw")" || return 1
    IFS=$'\t' read -r hex expected <<<"$probe"
    [ -n "$hex" ] && [ "${expected:-0}" -gt 0 ] || return 1
    actual="$(ch_query "SELECT count() FROM \`$DB\`.gdelt_tv_ngrams
        WHERE n = 1 AND ngram = unhex('$hex')
          AND time >= toDateTime('$day', 'UTC') - INTERVAL 1 HOUR AND time < toDateTime('$day', 'UTC') + INTERVAL 3 DAY
          AND toDate(time - toIntervalSecond(show_offset)) = toDate('$day')")" || return 1
    log "$day: the table holds $actual of the $expected rows of the day's most frequent 1-gram"
    [ "$actual" = "$expected" ]
}

# gdelt_tv_normalise_files <day dir> - prints how many files it rewrote.
#
# Some files end every line with one extra tab: a seventh, empty field after the show name. Found
# 2026-12-07 in 22 files of BBCNEWS and RT between 2014 and 2020 (BBCNEWS_20190908_210000_BBC_News
# 1-gram and 2-gram among them), always the whole file, and TSVRaw over six columns rejects the day
# with "Tab found where line feed is expected". Such a file is rewritten without that one trailing
# tab per line, which leaves its six fields exactly as published (an empty show stays empty: the
# line "...\t5\t\t" becomes "...\t5\t").
#
# Only that shape is repaired, and only when it covers every line of the file. Any other line that
# is not six fields - a mix inside one file, eight fields, a non-empty seventh - is a format this
# loader does not know, and stops the load (see gdelt_tv_fatal).
gdelt_tv_normalise_files() {
    local dir="$1" shapes f fixed=0 other
    shapes="$(ch_local --query "
        SELECT _file, count() AS lines, countIf(fields = 6) AS six,
               countIf(fields = 7 AND endsWith(line, '\t')) AS seven_empty
        FROM (SELECT _file, line, length(splitByChar('\t', line)) AS fields
              FROM file('$dir/files/*.gz', LineAsString))
        GROUP BY _file HAVING six != lines
        FORMAT TSVRaw")" || { warn "could not check the shape of the files in $dir"; return 1; }
    [ -n "$shapes" ] || { echo 0; return 0; }
    other="$(awk -F'\t' '$4 != $2' <<<"$shapes")"
    [ -z "$other" ] || gdelt_tv_fatal "$(basename "$dir"): files with lines that are neither six fields nor six plus an empty seventh (file, lines, six, seven-empty): $(head -3 <<<"$other" | tr '\t\n' ' ;')"
    while IFS=$'\t' read -r f _; do
        zcat "$dir/files/$f" | sed 's/\t$//' | gzip -1 > "$dir/files/$f.tmp" && mv "$dir/files/$f.tmp" "$dir/files/$f" \
            || gdelt_tv_fatal "$(basename "$dir"): could not rewrite $f"
        fixed=$((fixed + 1))
    done <<<"$shapes"
    echo "$fixed"
}

# gdelt_tv_check_files <day dir> - writes missing.txt: listed files that are absent or not a
# complete gzip stream (the bad ones are deleted so a retry starts clean).
gdelt_tv_check_files() {
    local dir="$1" f
    : > "$dir/missing.txt"
    while IFS= read -r f; do
        if [ ! -s "$dir/files/$f" ] || ! gzip -t "$dir/files/$f" 2>/dev/null; then
            rm -f "$dir/files/$f"
            echo "$f" >> "$dir/missing.txt"
        fi
    done < "$dir/inventory.txt"
}

# Five days in a row that fail for reasons other than a 404 mean the source, the network or the
# writer is in trouble, and the rest of the queue would fail the same way. A success truncates
# the counter. (The days run in parallel, so "in a row" is approximate; that is fine for a
# threshold whose job is to tell one bad day from a wall.)
gdelt_tv_count_failure() {
    echo "$1" >> "$WORK_DIR/consecutive_failures"
    if [ "$(wc -l < "$WORK_DIR/consecutive_failures")" -ge "${GDELT_TV_MAX_CONSECUTIVE_FAILURES:-5}" ]; then
        gdelt_tv_block "$(wc -l < "$WORK_DIR/consecutive_failures") days failed in a row: $(tr '\n' ' ' < "$WORK_DIR/consecutive_failures")"
    fi
}
