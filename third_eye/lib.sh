# The Internet Archive's Third Eye: https://archive.org/details/third-eye
#
# One archive.org item holding two daily files since 2017:
#
#   YYYY-MM-DD.tsv          the raw feed, ~20 MB and ~140,000 rows a day   -> third_eye_chyrons
#   YYYY-MM-DD-tweets.tsv   the filtered feed, ~0.6 MB, ~3,000 rows a day  -> third_eye_toots
#
# Measured 2026-11-28: 3,199 raw files (53.0 GB) from 2017-08-25 and 3,186 filtered ones (1.9 GB)
# from 2017-09-07, both to 2026-11-27. 183 days have no raw file at all - the archive's own outages,
# the longest 2021-03-17 to 2021-08-08 - and they are simply absent here too.
#
# The item's files are the whole of both feeds. https://archive.org/services/third-eye.php serves
# the same two feeds for the last few days, seven days per request at most, and is what the
# archive points people at; the daily files are where it archives them, so nothing here calls it.
#
# The item metadata (https://archive.org/metadata/third-eye) lists every file with its size, md5
# and mtime, which is everything the loader needs to decide what is new, what has changed and
# whether a download is intact. It also names the storage nodes, and the URL is built from them
# rather than taken from /download/, which redirects this host to European nodes that often will
# not connect (see textusenet/lib.sh, where that was measured).
#
# Throughput from this host, 2026-11-28: 0.5 to 2 MB/s per connection from the item's one node, so
# a day of raw feed is 10-40 seconds and the whole archive is about 55 GB at four connections:
# four to eight hours, bounded by archive.org, not by ClickHouse.

THIRD_EYE_ITEM="${THIRD_EYE_ITEM:-third-eye}"
THIRD_EYE_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"
# Four downloads at a time. A modest number on purpose: it is the Internet Archive.
THIRD_EYE_JOBS="${THIRD_EYE_JOBS:-4}"
# A file is loaded once its mtime has been still for this long. The item's upload history
# (third-eye_meta.sqlite, the archive's own S3 bookkeeping, inspected 2026-11-28) says a day's raw
# file is written about 00:01 UTC the next day and rewritten, complete, about 00:02 the day after:
# 2,700 of 3,182 days were written more than once, and for 3,148 of them the last write was within
# two days. Of the 34 later rewrites, every one since 2022 came within four days of the date and
# within three days of the previous write, so 72 hours of stillness skips the partial first version
# and the follow-up corrections, at the cost of a table that runs about five days behind. A file
# rewritten after that is still caught - its md5 no longer matches the ledger - and rebuilt.
THIRD_EYE_SETTLE_HOURS="${THIRD_EYE_SETTLE_HOURS:-72}"
# The listing is sanity-checked against this: a metadata response with fewer raw files than the
# archive had on 2026-11-28 is a broken response, not a shrinking archive, and loading "everything
# the listing names" from it would be a silent partial load.
THIRD_EYE_MIN_RAW_FILES="${THIRD_EYE_MIN_RAW_FILES:-3199}"

third_eye_table() {
    case "$1" in
        chyrons) echo third_eye_chyrons ;;
        toots)   echo third_eye_toots ;;
        *) die "unknown kind: $1" ;;
    esac
}

# third_eye_listing - fetches the item metadata and writes two files into $WORK_DIR:
#   source.tsv   kind, file, date, bytes, md5, mtime (epoch) - one line per daily file
#   nodes        d1 d2 dir
# Fresh every run: the point of the listing is to see today's rewrites.
third_eye_listing() {
    local meta="$WORK_DIR/metadata.json" n
    mkdir -p "$WORK_DIR"
    curl -sS --fail --retry 5 --retry-delay 10 --retry-all-errors --max-time 300 \
         --user-agent "$THIRD_EYE_UA" -o "$meta.tmp" "https://archive.org/metadata/$THIRD_EYE_ITEM" \
        || die "could not fetch the item metadata"
    mv "$meta.tmp" "$meta"
    # The JSON is someone else's data: parsed by python in isolated mode, from stdin, never eval'd.
    python3 -I -c '
import json, re, sys
m = json.load(sys.stdin)
s = m.get("workable_servers") or [x for x in (m.get("d1"), m.get("d2")) if x]
if not s or not m.get("dir"):
    sys.exit("no storage node in the metadata")
with open(sys.argv[2], "w") as f:
    print(s[0], s[1] if len(s) > 1 else s[0], m["dir"], file=f)
with open(sys.argv[1], "w") as out:
    for x in m.get("files", []):
        r = re.fullmatch(r"(\d{4}-\d\d-\d\d)(-tweets)?\.tsv", x.get("name", ""))
        if not r or not x.get("md5") or not x.get("size") or not x.get("mtime"):
            continue
        print("toots" if r.group(2) else "chyrons", x["name"], r.group(1),
              int(x["size"]), x["md5"], int(float(x["mtime"])), sep="\t", file=out)
' "$WORK_DIR/source.tsv.tmp" "$WORK_DIR/nodes" < "$meta" || die "could not parse the item metadata"
    sort -t$'\t' -k2,2 -o "$WORK_DIR/source.tsv.tmp" "$WORK_DIR/source.tsv.tmp"
    mv "$WORK_DIR/source.tsv.tmp" "$WORK_DIR/source.tsv"
    n="$(awk -F'\t' '$1 == "chyrons"' "$WORK_DIR/source.tsv" | wc -l)"
    [ "$n" -ge "$THIRD_EYE_MIN_RAW_FILES" ] \
        || die "the item lists only $n raw daily files, fewer than the $THIRD_EYE_MIN_RAW_FILES it had on 2026-11-28; refusing to treat that as the archive"
}

# third_eye_settled - the lines of source.tsv whose file has been still long enough to load.
third_eye_settled() {
    awk -F'\t' -v cut="$(( $(date -u +%s) - THIRD_EYE_SETTLE_HOURS * 3600 ))" '$6 <= cut' "$WORK_DIR/source.tsv"
}

# third_eye_ledger - file<TAB>md5 for every file the ledger holds.
third_eye_ledger() {
    ch_query "SELECT file, md5 FROM \`$DB\`.third_eye_files FINAL ORDER BY file FORMAT TSV"
}

# third_eye_download <file> <bytes> <md5>
#
# To $WORK_DIR/files/<file>, verified against the metadata's size and md5. A file already there
# with the right md5 is not fetched again. Tries the item's first node, then its second.
#
# A refusal stops the whole run rather than this file only: a marker in $WORK_DIR that every other
# worker checks before making a request, and that the parent dies on. Every file asked for here is
# one the metadata says exists, so a file that cannot be had from either node is not a gap in the
# archive - it is archive.org refusing us, and walking the rest of the queue into the same refusal
# would turn a transient block into a quietly partial dataset (see the chronicling_america story in
# the repository notes).
third_eye_download() {
    local file="$1" bytes="$2" md5="$3" dir="$WORK_DIR/files" d1 d2 path host got
    local marker="$WORK_DIR/blocked"
    [ ! -e "$marker" ] || return 1
    mkdir -p "$dir"
    if [ -s "$dir/$file" ] && [ "$(md5sum < "$dir/$file" | cut -c1-32)" = "$md5" ]; then
        return 0
    fi
    read -r d1 d2 path < "$WORK_DIR/nodes"
    for host in "$d1" "$d2"; do
        # --retry-all-errors because connect timeouts are what this host sees from archive.org and
        # plain --retry does not cover them; the speed guard because a stalled transfer otherwise
        # sits until --max-time. A whole file every time - at 20 MB a resume saves nothing.
        if curl -sS --fail --retry 4 --retry-delay 15 --retry-all-errors --connect-timeout 30 \
                --speed-limit 2000 --speed-time 60 --max-time 1800 \
                --user-agent "$THIRD_EYE_UA" -o "$dir/$file.part" "https://$host$path/$file"; then
            got="$(stat -c%s "$dir/$file.part")"
            if [ "$got" = "$bytes" ] && [ "$(md5sum < "$dir/$file.part" | cut -c1-32)" = "$md5" ]; then
                mv "$dir/$file.part" "$dir/$file"
                return 0
            fi
            warn "$file: got $got bytes from $host that do not match the metadata ($bytes bytes, md5 $md5)"
        fi
        [ "$host" != "$d2" ] || break
    done
    rm -f "$dir/$file.part"
    warn "$file: could not be downloaded intact from $d1 or $d2; stopping the run"
    : > "$marker"
    return 1
}

# third_eye_count <file> <date> - prints "<lines> <rows expected>" for a downloaded file.
#
# Counted by awk, apart from ClickHouse, so that the ledger's two numbers come from two different
# readers. A row is a line with at least five tab-separated fields whose first is a timestamp on
# the file's own day - the same rule third_eye_select applies, written a second time on purpose.
third_eye_count() {
    LC_ALL=C awk -F'\t' -v d="$2" '
        NF >= 5 && $1 ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9]:[0-9][0-9]$/ \
            && substr($1, 1, 10) == d { n++ }
        END { print NR, n + 0 }' "$1"
}

# third_eye_select <kind> <path> <date> - the clickhouse-local SELECT that turns one file into rows.
#
# Read as raw lines and split on the tab, not as TSV. The raw feed does not escape anything - a
# backslash in it is a backslash the OCR saw, thousands a day - and ClickHouse's TabSeparated would
# unescape "\N" into a NULL and "\t" into a tab. TSVRaw would read them right but dies on a line
# with a stray sixth field; splitting ourselves keeps the rest of the line as text instead.
#
# The filtered feed is escaped, as JSON strings, and is decoded into real newlines and characters.
# Some of its rows were truncated by the source in the middle of an escape and end in one
# backslash, which no JSON reader accepts; the odd trailing backslash is dropped first. Measured on
# 2017-09-07 and 2026-11-26: 66 and 16 such rows, and after the strip every row of both is valid.
#
# Every output column is named exactly as the table's: the insert is Native, which matches by name
# and silently defaults a column whose name it does not find.
#
# Assembled from quoted heredocs, so that not one of its backslashes passes through bash: the
# regular expressions below are SQL string literals, which is already one layer of escaping.
third_eye_select() {
    local kind="$1" path="$2" date="$3" head text tail
    IFS= read -r -d '' head <<'SQL' || true
SELECT
    f[2] AS channel,
    toDateTime(f[1], 'UTC') AS time,
    toUInt32OrZero(f[3]) AS duration,
    splitByString('/start/', f[4])[1] AS show,
    toUInt32OrZero(splitByString('/start/', f[4])[2]) AS show_offset,
SQL
    if [ "$kind" = toots ]; then
        # t0 is raw_text minus a final backslash that has no partner: an odd run of backslashes at
        # the end of the string.
        IFS= read -r -d '' text <<'SQL' || true
    if(isValidJSON(concat('"', t0, '"')), JSONExtractString(concat('"', t0, '"')), t0) AS text
FROM (
    SELECT f,
           if(match(raw_text, '(^|[^\\\\])(\\\\\\\\)*\\\\$'),
              substring(raw_text, 1, length(raw_text) - 1), raw_text) AS t0
SQL
    else
        IFS= read -r -d '' text <<'SQL' || true
    raw_text AS text
FROM (
    SELECT f, raw_text
SQL
    fi
    IFS= read -r -d '' tail <<'SQL' || true
    FROM (
        SELECT f, arrayStringConcat(arraySlice(f, 5), '\t') AS raw_text
        FROM (SELECT splitByChar('\t', line) AS f FROM file('__PATH__', LineAsString))
        WHERE length(f) >= 5
          AND match(f[1], '^\\d{4}-\\d\\d-\\d\\d \\d\\d:\\d\\d:\\d\\d$')
          AND startsWith(f[1], '__DATE__')
    )
)
SQL
    tail="${tail//__PATH__/$path}"
    printf '%s%s%s' "$head" "$text" "${tail//__DATE__/$date}"
}

# third_eye_days_in <table> <date> <date> - "<date><TAB><rows>" per day of the table in [from, to].
# channel leads the sort key, but there are five channels, so this reads five short ranges.
third_eye_days_in() {
    ch_query "SELECT toDate(time) AS d, count() FROM \`$DB\`.\`$1\`
              WHERE time >= toDateTime('$2', 'UTC') AND time < toDateTime('$3', 'UTC') + INTERVAL 1 DAY
              GROUP BY d ORDER BY d FORMAT TSV"
}


# third_eye_stage_files <kind> <staging> <listing file>
# Inserts each listed (already downloaded) file into the staging table and writes
# "<file>\t<lines>\t<rows>" for each to stdout. Then checks the staging table day by day against
# awk's count and dies on any difference: a file that did not load in full is not recorded. The
# check looks only at the listed days, because a rebuild's staging table also holds all the others.
third_eye_stage_files() {
    local kind="$1" s="$2" list="$3" days k file date bytes md5 mtime lr lines rows expect="" got
    days="$(cut -f3 "$list" | sort -u | sed "s/.*/'&'/" | paste -sd,)"
    while IFS=$'\t' read -r k file date bytes md5 mtime; do
        lr="$(third_eye_count "$WORK_DIR/files/$file" "$date")"
        lines="${lr% *}"; rows="${lr#* }"
        [ "$rows" -gt 0 ] || die "$file: no parseable rows in $lines lines"
        ch_insert_local "$s" "$(third_eye_select "$kind" "$WORK_DIR/files/$file" "$date")" \
            || die "$file: the insert into $s failed"
        expect+="$date"$'\t'"$rows"$'\n'
        printf '%s\t%s\t%s\n' "$file" "$lines" "$rows"
    done < "$list"
    got="$(ch_query "SELECT toDate(time) AS d, count() FROM \`$DB\`.\`$s\` WHERE toDate(time) IN ($days)
                     GROUP BY d ORDER BY d FORMAT TSV")"
    [ "$got" = "$(printf '%s' "$expect" | sort)" ] \
        || die "$s: rows per day [$(tr '\n\t' ' =' <<<"$got")] differ from the files [$(printf '%s' "$expect" | sort | tr '\n\t' ' =')]"
}

# third_eye_record <listing file> <counts file> - one ledger row per file, after its rows are in.
third_eye_record() {
    awk -F'\t' 'FILENAME == ARGV[1] { c[$1] = $2 "\t" $3; next } ($2 in c) {
                    print $2 "\t" $1 "\t" $3 "\t" $5 "\t" $4 "\t" $6 "\t" c[$2] }' "$2" "$1" \
        | ch --query "INSERT INTO \`$DB\`.third_eye_files (file, kind, date, md5, bytes, mtime, lines, rows_loaded)
                      SELECT c1, c2, toDate(c3), c4, c5, toDateTime(c6, 'UTC'), c7, c8
                      FROM input('c1 String, c2 String, c3 String, c4 String, c5 UInt64, c6 UInt32, c7 UInt32, c8 UInt32')
                      FORMAT TSV"
}

# third_eye_download_all <listing file> - downloads every listed file, $THIRD_EYE_JOBS at a time,
# and dies if any could not be had.
third_eye_download_all() {
    cut -f2,4,5 "$1" | DATASETS_NO_LOCK=1 xargs -P "$THIRD_EYE_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --download || true
    [ ! -e "$WORK_DIR/blocked" ] || die "archive.org stopped serving files; the run stops here and the next one resumes"
    local file
    while IFS=$'\t' read -r _ file _; do
        [ -s "$WORK_DIR/files/$file" ] || die "$file: missing after the download step"
    done < "$1"
}

# third_eye_line - prints its six arguments as one listing line.
third_eye_line() { printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$@"; }

# third_eye_load_group <kind> <listing file>
#
# A month of new files of one kind (or the handful a daily update finds): download, insert into a
# staging table of its own, check, move into the table, record. A month rather than a day because
# moving a staging table in copies its part's files one object at a time, and 220 moves are a
# better use of the disk than 6,400.
#
# The ledger rows are written after the move, so a run that dies between the two leaves days in the
# table that the ledger does not know about. That is looked for first, from the table, before
# anything is staged: a day already present with exactly the count its file yields is recorded and
# skipped, and a day present with any other count is handed to the rebuild - the only way to take
# rows out, since the disk takes no mutations.
third_eye_load_group() {
    local kind="$1" list="$2" t s first last present counts rebuild="$WORK_DIR/rebuild.tsv"
    local k file date bytes md5 mtime lr n
    t="$(third_eye_table "$kind")"
    first="$(cut -f3 "$list" | sort | sed -n 1p)"; last="$(cut -f3 "$list" | sort | tail -n 1)"
    third_eye_download_all "$list"

    present="$(third_eye_days_in "$t" "$first" "$last")"
    if [ -n "$present" ]; then
        : > "$list.keep"
        while IFS=$'\t' read -r k file date bytes md5 mtime; do
            n="$(awk -F'\t' -v d="$date" '$1 == d { print $2 }' <<<"$present")"
            if [ -z "$n" ]; then
                third_eye_line "$k" "$file" "$date" "$bytes" "$md5" "$mtime" >> "$list.keep"
                continue
            fi
            lr="$(third_eye_count "$WORK_DIR/files/$file" "$date")"
            if [ "$n" = "${lr#* }" ]; then
                log "$file: already in $t ($n rows) without a ledger row - an interrupted run; recording it"
                third_eye_line "$k" "$file" "$date" "$bytes" "$md5" "$mtime" > "$list.one"
                printf '%s\t%s\t%s\n' "$file" "${lr% *}" "$n" > "$list.one.counts"
                third_eye_record "$list.one" "$list.one.counts"
            else
                warn "$file: $t holds $n rows of $date but the file yields ${lr#* }; that day will be rebuilt"
                third_eye_line "$k" "$file" "$date" "$bytes" "$md5" "$mtime" >> "$rebuild"
            fi
        done < "$list"
        mv "$list.keep" "$list"
        rm -f "$list.one" "$list.one.counts"
        [ -s "$list" ] || return 0
    fi

    s="$(create_staging "$t" "${t}_stage_$(tr -d '-' <<<"${first:0:7}")")"
    counts="$list.counts"
    third_eye_stage_files "$kind" "$s" "$list" > "$counts"
    append_from_staging "$t" "$s"
    third_eye_record "$list" "$counts"
    log "$t: $(wc -l < "$counts") file(s) $first..$last, $(awk -F'\t' '{ s += $3 } END { print s + 0 }' "$counts") rows"
    # A file that is in the ledger needs no local copy any more.
    while IFS=$'\t' read -r _ file _; do rm -f "$WORK_DIR/files/$file"; done < "$list"
}

# third_eye_rebuild <kind> <listing file>
#
# Replaces the listed days of a table with the listed files' current contents. The disk takes no
# mutations, so this is the only way to take a day's old rows out: copy every other day into a
# staging table, add the listed files, check, and swap the staging table in whole. Minutes for the
# chyrons - a few hundred million narrow rows, server to server - and needed rarely: when the
# archive rewrites a file after the settling time, or a run died between a move and its ledger rows
# and left a day that does not match its file.
#
# Safe to re-run after a failure at any step: the swap is atomic, the ledger rows come after it,
# and a missing ledger row only makes the next run rebuild the same days again.
third_eye_rebuild() {
    local kind="$1" list="$2" t s days keep got file
    t="$(third_eye_table "$kind")"
    third_eye_download_all "$list"
    days="$(cut -f3 "$list" | sort -u | sed "s/.*/'&'/" | paste -sd,)"
    log "$t: rebuilding to replace $(wc -l < "$list") day(s): $days"
    s="$(create_staging "$t" "${t}_rebuild")"
    keep="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE toDate(time) NOT IN ($days)")"
    ch_query "INSERT INTO \`$DB\`.\`$s\` SELECT * FROM \`$DB\`.\`$t\` WHERE toDate(time) NOT IN ($days)" \
        --max_threads 8 --max_insert_threads 4
    got="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
    [ "$got" = "$keep" ] || die "$s: copied $got of the $keep rows to keep"
    third_eye_stage_files "$kind" "$s" "$list" > "$list.counts"
    replace_from_staging "$t" "$s"
    third_eye_record "$list" "$list.counts"
    log "$t: rebuilt; $(awk -F'\t' '{ s += $3 } END { print s + 0 }' "$list.counts") rows in the replaced days"
    while IFS=$'\t' read -r _ file _; do rm -f "$WORK_DIR/files/$file"; done < "$list"
}
