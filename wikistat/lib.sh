WIKI_DUMPS="https://dumps.wikimedia.org/other/pageviews"
WIKI_MIRROR="https://clickhouse-public-datasets.s3.amazonaws.com/wikistat/original"
# SELECT that parses pageviews-YYYYMMDD-HHMMSS.gz lines: "project.subproject path hits bytes"
wikistat_select() { # $1 = table function
    cat <<SQL
WITH parseDateTimeBestEffort(extract(_file, 'pageviews-([0-9-]+)\\\\.gz\$')) AS time,
     splitByChar(' ', line) AS values,
     splitByChar('.', values[1]) AS projects
SELECT time, projects[1] AS project, projects[2] AS subproject, decodeURLComponent(values[2]) AS path, toUInt64OrZero(values[3]) AS hits
FROM $1
WHERE length(values) >= 3
SQL
}
# wikistat_load_hour <YYYY-MM-DD HH:00:00>: downloads one hourly file, mirrors it to R2, inserts it. Returns 2 if not yet published.
wikistat_load_hour() {
    local t="$1" name url
    name="$(sql_scalar "formatDateTime(toDateTime('$t'), 'pageviews-%Y%m%d-%H0000.gz')")"
    url="$(sql_scalar "formatDateTime(toDateTime('$t'), '$WIKI_DUMPS/%Y/%Y-%m/')")$name"
    url_exists "$url" || return 2
    fetch "$url" "$name"
    r2_upload "$name" "$(r2_raw_prefix "pageviews/$(sql_scalar "formatDateTime(toDateTime('$t'), '%Y/%Y-%m')")/$name")"
    ch_insert_local wikistat "$(wikistat_select "file('$name', LineAsString)")"
    local _rc=$?
    # Keep the status of the work above: cleanup must not become this function's answer.
    # The caller resumes from a cursor it reads out of the table itself, and it already has
    # `elif [ $rc != 0 ]; then die` for a real failure - a branch that could never be reached
    # while a succeeding `rm` reported the whole function a success. So a failed insert was
    # logged as loaded, the loop moved to the next unit, and as soon as one of those landed the
    # cursor was past the failed unit for good: the permanent silent hole a cursor cannot go
    # back for, which is what ledgers were introduced elsewhere to avoid. adsb lost three days
    # to the same masking on 2026-11-30; see adsblol_load_day.
    rm -f "$name"
    return "$_rc"
}

################################################################################
# pagecounts-raw, 2007-12 to 2016-08 - the archive that came before pageviews
#
# A separate table and not an earlier slice of wikistat; see wikistat_pagecounts_old.sql for
# the ninefold reason. Everything below only differs from the pageviews loader above in three
# ways: there is no S3 mirror so every byte comes from dumps.wikimedia.org, the fourth column
# (bytes returned) is kept, and the unit of work is a month of hourly files rather than one
# hour, because 77,700 separate appends to a table on object storage is 77,700 sets of part
# files to pay for.
################################################################################

PC_BASE="${PC_BASE:-https://dumps.wikimedia.org/other/pagecounts-raw}"
PC_FIRST="${PC_FIRST:-2007-12}"
PC_LAST="${PC_LAST:-2016-08}"
# Two at a time against the Wikimedia Foundation's own dumps host, and do not raise it. This
# is a charity serving 3.7 TB it is not obliged to serve at all, there is no mirror to take
# the load instead, and the job finishes either way - it is only a question of whether it
# takes four days or two.
PC_JOBS="${PC_JOBS:-2}"
PC_PAUSE="${PC_PAUSE:-0.5}"
# How many downloads may fail in a row before the run gives up rather than walking the rest
# of the queue turning every hour into a warning. See docs/completeness-audit.md.
PC_MAX_FAILS="${PC_MAX_FAILS:-50}"
PC_UA="${PC_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

pc_fail_log()     { printf '%s/pc-consecutive-fails' "$WORK_DIR"; }
pc_blocked_mark() { printf '%s/pc-blocked' "$WORK_DIR"; }

pc_note_failure() {
    printf 'x\n' >> "$(pc_fail_log)"
    local n; n="$(wc -c < "$(pc_fail_log)" 2>/dev/null || echo 0)"
    if [ "$n" -ge "$PC_MAX_FAILS" ]; then
        : > "$(pc_blocked_mark)"
        warn "$PC_MAX_FAILS downloads failed in a row ($1); stopping the run"
    fi
}

# pc_select <table function> - parses "project title hits bytes", with the hour from the name.
pc_select() {
    cat <<SQL
WITH parseDateTimeBestEffort(extract(_file, 'pagecounts-([0-9-]+)\\\\.gz\$')) AS time,
     splitByChar(' ', line) AS values,
     splitByChar('.', values[1]) AS projects
SELECT time, projects[1] AS project, projects[2] AS subproject,
       decodeURLComponent(values[2]) AS path,
       toUInt64OrZero(values[3]) AS hits,
       toUInt64OrZero(values[4]) AS bytes
FROM $1
WHERE length(values) >= 3 AND notEmpty(values[1]) AND notEmpty(values[2])
SQL
}

# pc_months -> every YYYY-MM the archive publishes, oldest first.
pc_months() {
    local y
    for y in $(seq "${PC_FIRST%%-*}" "${PC_LAST%%-*}"); do
        curl -fsS --max-time 120 -A "$PC_UA" "$PC_BASE/$y/" 2>/dev/null \
            | grep -oE "$y-[0-9]{2}" | sort -u
    done | awk -v a="$PC_FIRST" -v b="$PC_LAST" '$1 >= a && $1 <= b'
}

# pc_hours <YYYY-MM> -> the hourly file names the month publishes.
#
# Retried: on 2026-12-12 the listings of 2011-11 and 2011-12 both came back empty in the same
# second, a network blip - they list 720 and 744 files - and the run stopped on them. An empty
# answer now waits a minute and asks again, five times, before the month is given up for this pass.
pc_hours() {
    local try out
    for try in 1 2 3 4 5; do
        out="$(curl -fsS --max-time 180 -A "$PC_UA" "$PC_BASE/${1%%-*}/$1/" 2>/dev/null \
               | grep -oE 'pagecounts-[0-9]{8}-[0-9]{6}\.gz' | sort -u)" || true
        [ -z "$out" ] || { printf '%s\n' "$out"; return 0; }
        [ "$try" = 5 ] || sleep 60
    done
    return 1
}

# pc_truncated_log -> the hours Wikimedia serves truncated, "file name<TAB>lines kept" per line.
# It outlives the run: those hours are loaded short on purpose, and this is where that is said.
pc_truncated_log() { printf '%s/pc-truncated-at-source' "$WORK_DIR"; }

# pc_one <YYYY-MM> <file name> - download one hourly file into the month's directory.
#
# Every file must pass gzip -t before it is kept. The month is loaded by a single
# file('pc-YYYY-MM/pagecounts-*.gz') insert, so one unreadable file fails the whole month:
# pagecounts-20091211-180000.gz did that to all of 2009-12 on 2026-11-16. That file is
# truncated on dumps.wikimedia.org itself - HTTP 200, 2.6 MB, "unexpected end of file" after
# 174,300 lines - so downloading it again cannot fix it. A file that fails the check twice is
# cut back to its complete lines and recompressed, and its name goes into pc_truncated_log;
# the ledger then records the short hour's real row count.
pc_one() {
    local ym="$1" name="$2" dir code attempt kept
    [ -e "$(pc_blocked_mark)" ] && return 1
    dir="$WORK_DIR/pc-$ym"; mkdir -p "$dir"
    [ -s "$dir/$name" ] && return 0
    local net
    for attempt in 1 2; do
        # HTTP 000 is no answer at all - DNS, a refused or reset connection - and curl's --retry
        # does not cover most of those. On 2026-12-10 a few seconds of it failed 50 hours in a
        # row in 3 seconds, tripped PC_MAX_FAILS, and the run sat dead for 16 hours with
        # Wikimedia serving normally. So a 000 waits a minute and tries again, up to five times,
        # before it counts towards the stop; a source that really refuses still stops the run.
        for net in 0 1 2 3 4 5; do
            code="$(curl -sS --max-time 1800 --retry 3 --retry-delay 10 \
                    --speed-limit 10000 --speed-time 300 -w '%{http_code}' \
                    -A "$PC_UA" -o "$dir/$name.part" "$PC_BASE/${ym%%-*}/$ym/$name" 2>/dev/null)" || code="${code:-000}"
            [ "$code" = 000 ] && [ "$net" -lt 5 ] || break
            rm -f "$dir/$name.part"
            sleep 60
        done
        if [ "$code" != "200" ]; then
            rm -f "$dir/$name.part"
            warn "$name: HTTP $code"
            pc_note_failure "the latest was $name"
            return 1
        fi
        gzip -t "$dir/$name.part" 2>/dev/null && break
        if [ "$attempt" = 1 ]; then
            warn "$name: failed gzip -t; downloading it again"
            sleep 10
            continue
        fi
        # The last line of the readable prefix is usually cut mid-record; drop it. gzip -dc
        # exits 1 on exactly the files this is for, and under pipefail that killed the worker
        # silently: the first run lost both truncated hours (2009-09-21 16:00, 2009-12-11 18:00).
        { gzip -dc "$dir/$name.part" 2>/dev/null || true; } | sed '$d' | gzip -1 > "$dir/$name.fixed"
        kept="$(gzip -dc "$dir/$name.fixed" | wc -l)"
        rm -f "$dir/$name.part"
        printf '%s\t%s\n' "$name" "$kept" >> "$(pc_truncated_log)"
        if [ "$kept" -eq 0 ]; then
            rm -f "$dir/$name.fixed"
            warn "$name: corrupt at source with nothing readable; the hour is left out"
            return 1
        fi
        mv "$dir/$name.fixed" "$dir/$name.part"
        warn "$name: truncated at source; loading its first $kept line(s)"
    done
    mv "$dir/$name.part" "$dir/$name"
    : > "$(pc_fail_log)"
    sleep "$PC_PAUSE"
}

# pc_pending_ledger <YYYY-MM> -> where a month's ledger rows wait between its append and the
# ledger insert. A file here means the rows are in wikistat_pagecounts_old already.
pc_pending_ledger() { printf '%s/pc-ledger-%s.tsv' "$WORK_DIR" "$1"; }

# pc_flush_ledger <file> - inserts a pending ledger file, retrying, and removes it once it is in.
pc_flush_ledger() {
    local f="$1" attempt
    for attempt in 1 2 3 4 5; do
        if ch --query "INSERT INTO \`$DB\`.wikistat_pagecounts_old_files (hour, rows) FORMAT TSV" < "$f"; then
            rm -f "$f"
            return 0
        fi
        warn "$(basename "$f"): the ledger insert failed (attempt $attempt of 5)"
        [ "$attempt" = 5 ] || sleep 300
    done
    return 1
}

# pc_month <YYYY-MM> - download the hours this month still owes, load them, record them.
#
# The whole month lands in one append rather than one an hour. A month is 40-65 GB on local
# disk and is deleted as soon as it is in; what it buys is 105 appends instead of 77,700.
pc_month() {
    local ym="$1" dir list todo n staged rows
    [ -e "$(pc_blocked_mark)" ] && return 1
    dir="$WORK_DIR/pc-$ym"; list="$WORK_DIR/pc-$ym.hours"; todo="$WORK_DIR/pc-$ym.todo"

    pc_hours "$ym" > "$list"
    # 2, not 1: the source did not answer, which says nothing about whether this script can load
    # a month, so pc_backfill does not count it towards its two-failures stop.
    [ -s "$list" ] || { warn "$ym: the month index is empty"; pc_note_failure "$ym index"; return 2; }
    # An hour already in the ledger is done. The ledger holds a DateTime; the file name holds
    # the same instant, so the comparison is made on the name the ledger would have produced.
    #
    # Minutes and seconds included: 2,679 of the first 18,601 files are stamped HH0001 or
    # similar (pagecounts-20071209-220001.gz), and the ledger keeps that :01. Formatting it as
    # %H0000 never matched them, so the 2026-12-06 re-run took them for missing and appended
    # 2007-12's 88 again - 260 million duplicate rows, dropped by part before they merged.
    #
    # And a ledger query that fails must stop the month, not read as an empty ledger: that
    # would put every hour on the to-do list and duplicate the whole month.
    local done_list="$WORK_DIR/pc-$ym.done"
    if ! ch_query "SELECT formatDateTime(hour, 'pagecounts-%Y%m%d-%H%i%S.gz')
                   FROM \`$DB\`.wikistat_pagecounts_old_files FINAL
                   WHERE toYYYYMM(hour) = ${ym/-/} ORDER BY 1 FORMAT TSV" > "$done_list"; then
        rm -f "$list" "$done_list"; warn "$ym: could not read the ledger"; return 1
    fi
    comm -23 "$list" "$done_list" > "$todo"
    rm -f "$done_list"
    if [ ! -s "$todo" ]; then
        rm -f "$list" "$todo"; log "$ym: already loaded"; return 0
    fi

    log "$ym: $(grep -c . "$todo") hour(s) to fetch, $PC_JOBS at a time"
    rm -rf "$dir"; mkdir -p "$dir"
    export DATASETS_NO_LOCK=1
    # $SCRIPT_PATH, not "$DATASET_DIR/populate/run.sh". Every other loader in this repository
    # spells that path out because for them the action IS populate; here it is not, and the
    # copied line handed 534 hourly file names to the pageviews backfill, which ignored them
    # and started two more copies of itself on top of the one already running. They raced into
    # the same wikistat_staging and committed 46 million duplicate rows of month 202308 before
    # being killed. dataset_init sets SCRIPT_PATH to the script that is actually running.
    xargs -P "$PC_JOBS" -I{} "$SCRIPT_PATH" --hour "$ym" {} < "$todo" || true
    if [ -e "$(pc_blocked_mark)" ]; then
        rm -rf "$dir" "$list" "$todo"
        return 1
    fi
    n="$(find "$dir" -name 'pagecounts-*.gz' -type f | wc -l)"
    [ "$n" -gt 0 ] || { rm -rf "$dir" "$list" "$todo"; warn "$ym: nothing downloaded"; return 1; }

    # Hours the source has but that hold nothing: valid 47-byte gzips of zero lines, from when
    # the counters were down - 23 in 2008-03, 28 from 2010-06-16 16:00. Without a ledger row
    # every run downloaded them again and failed the month on "No data to insert", and two such
    # months in a row would trip pc_backfill's two-failures stop. They go into the ledger with
    # rows = 0, so they are done and the gap is visible in a query, and the rest of the month
    # loads as usual. Safe to record before the append: they have no rows to duplicate.
    local f empty="$WORK_DIR/pc-$ym.empty"
    : > "$empty"
    for f in "$dir"/pagecounts-*.gz; do
        [ -n "$(gzip -dc "$f" 2>/dev/null | head -c 1)" ] && continue
        f="$(basename "$f" .gz)"; f="${f#pagecounts-}"   # YYYYMMDD-HHMMSS
        printf '%s-%s-%s %s:%s:%s\t0\n' "${f:0:4}" "${f:4:2}" "${f:6:2}" "${f:9:2}" "${f:11:2}" "${f:13:2}" >> "$empty"
        rm -f "$dir/pagecounts-$f.gz"
    done
    if [ -s "$empty" ]; then
        n="$(grep -c . "$empty")"
        pc_flush_ledger "$empty" || { rm -rf "$dir" "$list" "$todo" "$empty"; warn "$ym: could not record the empty hours"; return 1; }
        log "$ym: $n hour(s) are empty at source; recorded with 0 rows"
    fi
    rm -f "$empty"
    n="$(find "$dir" -name 'pagecounts-*.gz' -type f | wc -l)"
    if [ "$n" -eq 0 ]; then
        rm -rf "$dir" "$list" "$todo"; log "$ym: nothing but empty hours left to load"; return 0
    fi

    staged="$(create_staging wikistat_pagecounts_old "pc_stage_${ym/-/_}")"
    # clickhouse-local reads the files, not the server. `/home/ubuntu` is 0750 and the server
    # runs as `clickhouse`, so a server-side `file('/home/ubuntu/datasets/.state/...')` cannot
    # even stat the directory: it fails with `posix_stat ... Permission denied`, which reads
    # like a corrupt path rather than what it is. This loader did that for 82 consecutive
    # months between 2026-11-09 and 2026-11-14 - downloading 40-65 GB from Wikimedia, failing
    # the insert, deleting the files and moving on - and loaded not one row. The warning was
    # in the log every time and the table stayed empty, because a month that fails is a month
    # with no ledger rows, and nothing was watching an empty ledger.
    #
    # Every other loader here reads local files through `ch_insert_local` for this reason.
    local insert_args=(--max_threads "${PC_THREADS:-8}" --input_format_allow_errors_ratio 0.001)
    CH_INSERT_ARGS=(--max_insert_threads "${PC_THREADS:-8}")
    # In batches of PC_BATCH files (a day), each retried on its own. The writer's memory is
    # shared with every other loader and sits near its limit; whatever asks for memory during a
    # spike fails, however little it uses. A whole month went in as one three-hour insert, and
    # 2011-04 lost that lottery four times out of four (2026-12-09..11) at ~280 MiB of its own.
    # A batch takes minutes, so a spike now costs one batch and a five-minute wait.
    #
    # Each batch goes into a table of its own, so a failed one is cleared by recreating that
    # table; a finished one is moved into the month's staging table (append_from_staging, one
    # MOVE PARTITION). The month still reaches wikistat_pagecounts_old in one atomic move below.
    local batch_dir b load_try nb=0 f
    b="${staged}_batch"
    while :; do
        batch_dir="$dir/batch"
        rm -rf "$batch_dir"; mkdir -p "$batch_dir"
        for f in $(find "$dir" -maxdepth 1 -name 'pagecounts-*.gz' -type f | sort | head -n "${PC_BATCH:-24}"); do
            mv "$f" "$batch_dir/"
        done
        [ -n "$(ls -A "$batch_dir")" ] || break
        nb=$((nb + 1))
        for load_try in 1 2 3 4 5; do
            create_staging wikistat_pagecounts_old "$b" > /dev/null \
                && ch_insert_local "$b" "$(pc_select "file('$batch_dir/pagecounts-*.gz', LineAsString)")" \
                                   "${insert_args[@]}" \
                && append_from_staging "$staged" "$b" \
                && break
            if [ "$load_try" = 5 ]; then
                ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$b\` $DROP_LIMITS" || true
                ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS" || true
                rm -rf "$dir" "$list" "$todo"; warn "$ym: batch $nb failed five times; nothing loaded"; return 1
            fi
            warn "$ym: batch $nb failed (attempt $load_try of 5); retrying in 5 minutes"
            sleep 300
        done
        rm -rf "$batch_dir"
    done
    log "$ym: $nb batch(es) staged"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staged\`")"
    if [ "${rows:-0}" -eq 0 ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"
        rm -rf "$dir" "$list" "$todo"; warn "$ym: parsed no rows from $n file(s)"; return 1
    fi
    # Per-hour counts before the staging table goes, so the ledger records what each hour
    # actually contributed and a short hour is visible afterwards without the files.
    #
    # Both steps are checked by hand. pc_backfill calls this function as `if pc_month`, and set -e
    # does nothing inside a function called from an `if`: on 2026-12-08 the writer hit its memory
    # limit (148.8 GiB, other loaders) during 2010-10's ledger insert, the error was printed and
    # ignored, the 4,054,631,520 rows were appended with no ledger rows, and the next run would
    # have loaded them all again. The ledger was rebuilt from the table by hand.
    #
    # So the ledger is computed first, into a file, while nothing has been committed; then the
    # month is appended, which is one MOVE PARTITION and all-or-nothing; then the file goes into
    # the ledger, a few hundred rows that need no memory to speak of. A failure before the
    # append loads nothing. A ledger write that fails after it leaves the file behind, and the
    # next run writes pending files before it computes a single to-do list - so the month cannot
    # be taken for missing. (Undoing ledger rows with DELETE was tried and rejected: on
    # 2026-12-08 a lightweight delete on this table sat in the mutation queue for minutes.)
    local attempt=0 ledger
    ledger="$(pc_pending_ledger "$ym")"
    until ch_query "SELECT time, count() FROM \`$DB\`.\`$staged\` GROUP BY time ORDER BY time
                    FORMAT TSV" > "$ledger.part" && [ -s "$ledger.part" ]; do
        attempt=$((attempt + 1))
        if [ "$attempt" -ge 3 ]; then
            rm -f "$ledger.part"
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS" || true
            rm -rf "$dir" "$list" "$todo"; warn "$ym: could not count the staged hours; nothing loaded"; return 1
        fi
        warn "$ym: counting the staged hours failed; retrying in 5 minutes"
        sleep 300
    done
    if ! append_from_staging wikistat_pagecounts_old "$staged"; then
        rm -f "$ledger.part"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\` $DROP_LIMITS" || true
        rm -rf "$dir" "$list" "$todo"; warn "$ym: the append failed; nothing loaded"; return 1
    fi
    mv "$ledger.part" "$ledger"
    pc_flush_ledger "$ledger" \
        || die "$ym is in wikistat_pagecounts_old but its ledger rows are not; they are in $ledger,
     and the next run writes them before anything else. Do not delete that file."
    rm -rf "$dir" "$list" "$todo"
    log "$ym: $(printf "%'d" "$rows") rows from $n hour(s)"
}

# pc_backfill - every month of the archive, oldest first.
pc_backfill() {
    local ym months
    mkdir -p "$WORK_DIR"
    rm -f "$(pc_blocked_mark)" "$(pc_fail_log)"
    # Months appended by an earlier run whose ledger rows did not make it in. Before any to-do
    # list is computed, or those months would read as missing and be appended a second time.
    local f
    for f in "$WORK_DIR"/pc-ledger-*.tsv; do
        [ -e "$f" ] || continue
        log "$(basename "$f"): writing ledger rows an earlier run left pending"
        pc_flush_ledger "$f" || die "could not write the pending ledger $f; not starting, or its month would be loaded twice"
    done
    months="$WORK_DIR/pc-months"
    pc_months > "$months"
    [ -s "$months" ] || die "could not list $PC_BASE - the dumps host is not serving us"
    log "$(grep -c . "$months") month(s) between $PC_FIRST and $PC_LAST"
    # Two consecutive months that download fine and then fail to load is a bug in this script,
    # not weather. The first version of this loop treated every failure as transient and went
    # on to the next month; it ran for five days, fetched 82 months and loaded none of them,
    # and the only evidence was a warning per month in a log nobody reads. A load failure now
    # stops the run on the second one.
    #
    # Several passes. A month that fails for a passing reason - the writer out of memory, as
    # 2011-08 was on 2026-12-11, or a listing that did not answer - is otherwise skipped until
    # somebody notices and starts another run, and in December 2026 that cost two days. Each
    # pass goes over every month; loaded months cost a second each, so a later pass only does
    # the months that failed. The run ends when a pass has no failures, or fails after
    # PC_PASSES with the months that are still owed named.
    local load_fails rc pass failed
    for pass in $(seq 1 "${PC_PASSES:-3}"); do
        failed=()
        load_fails=0
        while read -r ym; do
            [ -n "$ym" ] || continue
            pc_month "$ym" && rc=0 || rc=$?
            if [ "$rc" = 0 ]; then
                load_fails=0
            elif [ "$rc" = 2 ]; then
                failed+=("$ym")   # the source did not answer; not this script's failure
            elif [ ! -e "$(pc_blocked_mark)" ]; then
                failed+=("$ym")
                load_fails=$((load_fails + 1))
                [ "$load_fails" -lt 2 ] \
                    || die "$ym and the month before it downloaded but would not load. That is this
     script's problem, not the source's; the earlier months that did load are in
     wikistat_pagecounts_old_files and a re-run continues from there."
            fi
            if [ -e "$(pc_blocked_mark)" ]; then
                rm -f "$(pc_blocked_mark)" "$(pc_fail_log)"
                die "dumps.wikimedia.org stopped serving us at $ym. What is loaded is recorded in
     wikistat_pagecounts_old_files; re-run later to continue - do not raise PC_JOBS."
            fi
        done < "$months"
        [ ${#failed[@]} -gt 0 ] || break
        if [ "$pass" = "${PC_PASSES:-3}" ]; then
            rm -f "$(pc_fail_log)" "$months"
            die "after $pass passes these months are still not loaded: ${failed[*]}. Re-run to try them again."
        fi
        log "pass $pass done; ${#failed[@]} month(s) failed (${failed[*]}); another pass in 10 minutes"
        sleep 600
    done
    rm -f "$(pc_fail_log)" "$months"
}
