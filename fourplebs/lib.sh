# 4plebs: eleven 4chan boards, 2013 to now, out of a FoolFuuka/Asagi archive.
#
# https://archive.org/details/4plebs-org-data-dump-2026-01 - 96.1 GB in eleven `.csv.tar.gz`,
# one per board, uploaded by 4plebs' own operator. A new dump appears roughly once a year
# (2024-01, then 2026-01) and each is the whole archive again, not an increment.
#
# 4plebs runs FoolFuuka with the Asagi scraper, which is the standard stack for 4chan archives
# and the reason the schema below looks the way it does. Asagi's board table has 32 columns;
# the published dump has 27. The five it leaves out are `doc_id`, `media_id`, `poster_ip`,
# `delpass` and `exif` - and the two that matter are `poster_ip` and `delpass`, which are the
# reason this is publishable at all.
#
# ## The CSV is not CSV
#
# It is MySQL `SELECT ... INTO OUTFILE`: fields terminated by `,`, enclosed by `"`, escaped by
# `\`, NULL written as a bare `\N`. No CSV reader will take it, including ClickHouse's, which
# wants `""` for an embedded quote and treats a backslash as data - so a comment containing a
# quote ends the field early and shifts every column after it, silently.
#
# `asagi2tsv.c` converts it. The insight is that MySQL's escaping *is* ClickHouse's
# TabSeparated escaping, so the only work is dropping the enclosing quotes and turning the
# unquoted commas into tabs; every backslash escape passes through meaning the same thing on
# both sides. It is forty lines of C and runs at 680 MB/s, which matters when the input is
# 360 GB.
#
# ## One board, one stream
#
# `curl | zcat | tar -xO | asagi2tsv | clickhouse-local` - nothing is ever written to disk, so
# the 96 GB download and the 360 GB of CSV cost one board's worth of pipe. The ledger records
# a board when its swap is done, so a run that dies resumes at the next board rather than the
# next byte; the largest board is /pol/ at 53 GB and about forty minutes.

PLEBS_ITEM="${PLEBS_ITEM:-}"                 # empty = discover the newest data dump
PLEBS_UA="${PLEBS_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
PLEBS_THREADS="${PLEBS_THREADS:-16}"

# What 4chan calls each board, for fourplebs_boards. The dump has no such metadata.
plebs_title() {
    case "$1" in
        pol) echo "Politically Incorrect" ;;  tv)  echo "Television & Film" ;;
        tg)  echo "Traditional Games" ;;      sp)  echo "Sports" ;;
        x)   echo "Paranormal" ;;             adv) echo "Advice" ;;
        o)   echo "Auto" ;;                   s4s) echo "Shit 4chan Says" ;;
        trv) echo "Travel" ;;                 hr)  echo "High Resolution" ;;
        f)   echo "Flash" ;;                  *)   echo "$1" ;;
    esac
}

# plebs_item -> the identifier of the newest 4plebs *data* dump on archive.org
#
# The image dumps are in the same search results and are twenty terabytes of JPEGs; the data
# dumps are the ones named `4plebs-org-data-dump-<year>-<month>`, and only those are wanted.
plebs_item() {
    [ -z "$PLEBS_ITEM" ] || { printf '%s\n' "$PLEBS_ITEM"; return 0; }
    curl -fsSL --max-time 180 -A "$PLEBS_UA" \
        'https://archive.org/advancedsearch.php?q=identifier%3A4plebs-org-data-dump-*&fl%5B%5D=identifier&rows=50&output=json' \
        | python3 -c "
import json, sys, re
ids = [d['identifier'] for d in json.load(sys.stdin)['response']['docs']
       if re.fullmatch(r'4plebs-org-data-dump-\d{4}-\d{2}', d['identifier'])]
print(sorted(ids)[-1] if ids else '')"
}

# plebs_files <item> -> "<name> <size>" per board file, largest last so the quick wins land first
#
# The download host comes from the item's own metadata. archive.org's /download/ URL answers
# with a 302 to whichever node it likes, and the EU nodes have been dead for this collection
# before now; `d1` is the node that actually holds the item.
plebs_files() {
    curl -fsSL --max-time 180 -A "$PLEBS_UA" "https://archive.org/metadata/$1" | python3 -c "
import json, sys
d = json.load(sys.stdin)
print('HOST', d['d1'] or d['server'], d['dir'])
for f in sorted(d['files'], key=lambda x: int(x.get('size', 0))):
    if f['name'].endswith('.csv.tar.gz'):
        print(f['name'], f['size'])"
}

# plebs_loaded <item> <board>
plebs_loaded() {
    local n
    n="$(ch_query "SELECT posts FROM \`$DB\`.fourplebs_files FINAL
                   WHERE dump = '$1' AND board = '$2'")"
    [ -n "$n" ] && [ "$n" != 0 ]
}

# plebs_build - compile the converter once per run; it is forty lines and takes no time
plebs_build() {
    PLEBS_BIN="$WORK_DIR/asagi2tsv"
    if [ ! -x "$PLEBS_BIN" ] || [ "$DATASET_DIR/asagi2tsv.c" -nt "$PLEBS_BIN" ]; then
        log "compiling asagi2tsv"
        cc -O2 -o "$PLEBS_BIN" "$DATASET_DIR/asagi2tsv.c" || die "could not compile asagi2tsv.c"
    fi
}

# plebs_load_board <item> <host> <dir> <file> <bytes>
#
# One pipe from archive.org to the writer. `set -o pipefail` is on from common.sh, so a failure
# anywhere in it fails the whole thing; the staging table is dropped and the board is simply
# not recorded, which is what makes the next run pick it up again.
plebs_load_board() {
    local item="$1" host="$2" dir="$3" file="$4" bytes="$5"
    local board="${file%.csv.tar.gz}" staged query rows qid t0 t1
    local CH_INSERT_ARGS=(--min_insert_block_size_rows 20000000
                          --min_insert_block_size_bytes 2000000000)

    query="$(sed -e "s|__BOARD__|$board|g" -e "s|__FILE__|/dev/stdin|g" \
             "$DATASET_DIR/extract/posts.sql")"
    staged="$(create_staging fourplebs_posts "fourplebs_stage_$board")"
    qid="plebs-$board-$$"
    t0="$(date +%s)"
    log "/$board/: streaming $file ($(numfmt --to=iec "$bytes"))"
    if ! curl -fsSL --http1.1 --max-time 21600 --retry 5 --retry-delay 30 --retry-all-errors \
              --speed-limit 200000 --speed-time 300 -A "$PLEBS_UA" \
              "https://$host$dir/$file" \
         | zcat \
         | tar -xOf - \
         | "$PLEBS_BIN" \
         | clickhouse local --max_threads "$PLEBS_THREADS" --max_memory_usage 20000000000 \
                            --query "$query FORMAT Native" \
         | ch "${CH_INSERT_ARGS[@]}" --query_id "$qid" \
              --query "INSERT INTO \`$DB\`.\`$staged\` FORMAT Native"
    then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"
        die "/$board/: the stream failed"
    fi
    t1="$(date +%s)"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staged\`")"
    [ "${rows:-0}" -gt 0 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"
                                die "/$board/: nothing was read"; }
    # Appended, not replaced: one board at a time into a table that holds all eleven.
    append_from_staging fourplebs_posts "$staged"
    ch_query "INSERT INTO \`$DB\`.fourplebs_files (dump, board, file, bytes, posts)
              VALUES ('$item', '$board', '$file', $bytes, $rows)"
    log "/$board/: $(printf "%'d" "$rows") posts in $((t1 - t0))s"
}

# plebs_boards_table - rebuilt from the posts once every board is in
plebs_boards_table() {
    local b titles=()
    for b in $(ch_query "SELECT DISTINCT board FROM \`$DB\`.fourplebs_posts ORDER BY board"); do
        titles+=("WHEN '$b' THEN '$(plebs_title "$b" | sed "s/'/''/g")'")
    done
    full_load fourplebs_boards "
        SELECT board,
               CASE board ${titles[*]} ELSE board END AS title,
               count() AS posts, countIf(op) AS threads,
               min(time) AS first, max(time) AS last,
               countIf(media_hash != '') AS with_file, countIf(deleted) AS deleted,
               now() AS loaded_at
        FROM \`$DB\`.fourplebs_posts GROUP BY board"
}

# plebs_run - the whole load.
plebs_run() {
    local item host dir file bytes line board done=0 total=0

    item="$(plebs_item)"
    [ -n "$item" ] || die "no 4plebs data dump found on archive.org"
    log "the newest 4plebs data dump is $item"
    plebs_build

    # A new dump is the whole archive again, so it replaces rather than adds to the last one.
    if [ "$(state_get item)" != "$item" ]; then
        if [ "$(state_get item)" != "" ]; then
            log "new dump: clearing what $(state_get item) loaded"
            ch_query "TRUNCATE TABLE \`$DB\`.fourplebs_posts"
        fi
        state_set item "$item"
    fi

    while read -r line; do
        case "$line" in
            HOST\ *) host="$(awk '{print $2}' <<<"$line")"; dir="$(awk '{print $3}' <<<"$line")"; continue ;;
        esac
        file="$(awk '{print $1}' <<<"$line")"; bytes="$(awk '{print $2}' <<<"$line")"
        board="${file%.csv.tar.gz}"
        total=$((total + 1))
        if [ "${PLEBS_FORCE:-0}" != 1 ] && plebs_loaded "$item" "$board"; then
            log "/$board/: already loaded from $item"
            done=$((done + 1)); continue
        fi
        plebs_load_board "$item" "$host" "$dir" "$file" "$bytes"
        done=$((done + 1))
    done < <(plebs_files "$item")

    [ "$done" = "$total" ] || die "only $done of $total boards loaded"
    log "rebuilding fourplebs_boards"
    plebs_boards_table
    log "done: $item, $total boards"
}
