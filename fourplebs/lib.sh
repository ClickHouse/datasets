# 4plebs: eleven 4chan boards, 2013 to now, out of a FoolFuuka/Asagi archive.
#
# https://archive.org/details/4plebs-org-data-dump-2026-01 - 96.1 GB in eleven `.csv.tar.gz`,
# one per board, uploaded by 4plebs' own operator. A new dump appears roughly once a year
# (2024-01, then 2026-01) and each is the whole archive again, not an increment.
#
# 4plebs runs FoolFuuka with the Asagi archiver, which is the standard stack for 4chan archives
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

################################################################################
# The images: thirty-two terabytes of tarballs, a separate job from the text.
################################################################################
#
# 4plebs publishes the files separately from the database, as per-board tarballs on the
# Internet Archive - 3,921 of them across 28 items for the 2024-01 snapshot, between one and
# forty-seven gigabytes each. They are full-size images only; the archive carries no
# thumbnails.
#
# The tarball is downloaded with aria2c rather than streamed with curl. A 47 GB stream that
# dies at 90% has to start again, and over two days of transfer that happens; aria2c resumes.
# Peak disk is one tarball.

# Connections per file. Measured against archive.org on 2026-11-12: four connections give
# 4 MB/s and sixteen give 11 MB/s on the same 435 MB tarball, so the default is sixteen -
# one stream's worth of parallelism, which is what their servers are set up for, rather
# than more simultaneous requests.
#
# At 11 MB/s the whole thirty-two terabytes is about thirty-four days. PLEBS_IMAGE_PARALLEL
# fetches several tarballs at once and divides that, at the cost of as many times the
# connections. archive.org is a charity and this is their bandwidth, so it stays at one and
# raising it is a decision rather than a default.
PLEBS_IMAGE_JOBS="${PLEBS_IMAGE_JOBS:-16}"
PLEBS_IMAGE_PARALLEL="${PLEBS_IMAGE_PARALLEL:-1}"   # tarballs at once; read the note above
PLEBS_IMAGE_DUMP="${PLEBS_IMAGE_DUMP:-}"      # e.g. 2024-01; empty = the largest snapshot

# plebs_image_items -> "<item>" per line, for the snapshot being loaded
#
# The image dumps come in dated snapshots and each is the whole archive again, split into
# ~1 TB items. The newest is not always the one to take: 2026-01 was still being uploaded at
# 5.5 TB when 2024-01 was complete at 32 TB. So the rule is the largest, not the newest, and
# the chosen date is logged.
plebs_image_items() {
    curl -fsSL --max-time 300 -A "$PLEBS_UA" \
        'https://archive.org/advancedsearch.php?q=identifier%3A4plebs-org-image-dump-*&fl%5B%5D=identifier&fl%5B%5D=item_size&rows=500&output=json' \
      | python3 -c "
import json, re, sys, collections
want = '''${PLEBS_IMAGE_DUMP}'''.strip()
docs = json.load(sys.stdin)['response']['docs']
by = collections.defaultdict(list)
size = collections.Counter()
for d in docs:
    m = re.match(r'4plebs-org-image-dump-(\d{4}-\d{2})', d['identifier'])
    if not m:
        continue
    by[m.group(1)].append(d['identifier'])
    size[m.group(1)] += d.get('item_size') or 0
if not by:
    sys.exit('no image dumps found')
pick = want or max(size, key=lambda k: size[k])
print('# %s: %d items, %.1f TB' % (pick, len(by[pick]), size[pick] / 1e12), file=sys.stderr)
for i in sorted(by[pick]):
    print(i)"
}

# plebs_image_loaded <item> <file>
#
# The test is whether the ledger has a row, not whether that row counted anything: a tarball
# that legitimately holds no images is done, and asking for images > 0 would fetch it again on
# every run for ever.
plebs_image_loaded() {
    local n
    n="$(ch_query "SELECT count() FROM \`$DB\`.fourplebs_image_files FINAL
                   WHERE item = '$1' AND file = '$2'")"
    [ "${n:-0}" != 0 ]
}

# plebs_image_tar <item> <host> <dir> <file> <bytes>
plebs_image_tar() {
    local item="$1" host="$2" dir="$3" file="$4" bytes="$5"
    local board="${file%%-*}" path="$WORK_DIR/$file" rows t0 t1
    t0="$(date +%s)"
    rm -f "$path" "$path.aria2"
    aria2c --quiet --continue=true --max-connection-per-server="$PLEBS_IMAGE_JOBS" \
           --split="$PLEBS_IMAGE_JOBS" --max-tries=20 --retry-wait=15 --timeout=120 \
           --user-agent="$PLEBS_UA" --dir="$WORK_DIR" --out="$file" \
           "https://$host$dir/$file" \
      || { rm -f "$path"; die "$file: could not download"; }
    [ "$(stat -c %s "$path")" = "$bytes" ] \
      || { rm -f "$path"; die "$file: got $(stat -c %s "$path") bytes, the item said $bytes"; }

    # One tarball, one insert, one part. The block size is in rows because the rows are images:
    # twenty thousand of them at a hundred kilobytes is two gigabytes, which is the memory this
    # is allowed to hold while it forms a block.
    # The row count comes from the streamer's own tally on stderr, not from counting the table
    # afterwards: a LIKE over thirty-two terabytes, once per tarball, would cost more than the
    # load.
    # The block size and the memory limit are a pair, and the first setting of them was too
    # tight. A tarball is five or six gigabytes of blobs, and at a two-gigabyte insert block
    # ClickHouse asked for a single 8.09 GiB chunk and wanted 24.10 GiB against a limit of 20 -
    # which killed the run on hr-1426, 1,426 tarballs in, after a day and a half. A column of
    # multi-megabyte strings grows by doubling, so the peak is several times the block, and the
    # block is now one gigabyte against a fifty-gigabyte limit. Roughly six parts a tarball
    # instead of three; parts_to_throw_insert is 12,000 and merges keep up.
    #
    # An empty tarball is not a failure, and it reaches here as one: 4plebs publishes a
    # 320-byte placeholder for a board and time bucket it archived nothing in - hr-0016.tar.gz
    # is one - the streamer writes no rows, and the client refuses an empty RowBinary stream
    # with NO_DATA_TO_INSERT. That stopped the whole thirty-four-day run two hours in, on the
    # fortieth file of 3,921, twice.
    local err
    if ! err="$(python3 "$DATASET_DIR/images.py" "$board" "$path" 2>"$WORK_DIR/$file.count" \
                | ch --max_insert_block_size 20000 --min_insert_block_size_bytes 1000000000 \
                     --max_memory_usage 50000000000 \
                     --query "INSERT INTO \`$DB\`.fourplebs_images FORMAT RowBinary" 2>&1)"; then
        case "$err" in
            *NO_DATA_TO_INSERT*) ;;
            *) cat "$WORK_DIR/$file.count" >&2; log "$err"
               rm -f "$path" "$WORK_DIR/$file.count"; die "$file: did not load" ;;
        esac
    fi
    rm -f "$path"
    t1="$(date +%s)"
    rows="$(sed -n 's/.*: \([0-9]*\) images.*/\1/p' "$WORK_DIR/$file.count")"
    rm -f "$WORK_DIR/$file.count"
    [ -n "$rows" ] || die "$file: the streamer reported no count"
    ch_query "INSERT INTO \`$DB\`.fourplebs_image_files (item, file, board, bytes, images)
              VALUES ('$item', '$file', '$board', $bytes, ${rows:-0})"
    log "$file: $(printf "%'d" "$rows") images, $(numfmt --to=iec "$bytes") in $((t1 - t0))s"
}

plebs_images_run() {
    local item host dir file bytes line n=0 total=0
    create_tables
    for item in $(plebs_image_items); do
        while read -r line; do
            case "$line" in
                HOST\ *) host="$(awk '{print $2}' <<<"$line")"
                         dir="$(awk '{print $3}' <<<"$line")"; continue ;;
            esac
            file="$(awk '{print $1}' <<<"$line")"; bytes="$(awk '{print $2}' <<<"$line")"
            case "$file" in *.tar.gz) ;; *) continue ;; esac
            total=$((total + 1))
            if plebs_image_loaded "$item" "$file"; then continue; fi
            plebs_image_tar "$item" "$host" "$dir" "$file" "$bytes"
            n=$((n + 1))
            [ $((n % 25)) -ne 0 ] || log "$n tarballs this run, $(table_rows fourplebs_images) images"
        done < <(plebs_image_files "$item")
        log "$item done"
    done
    log "done: $(table_rows fourplebs_images) images from $total tarballs"
}

# plebs_image_files <item> -> "HOST <host> <dir>" then "<name> <size>" per tarball
plebs_image_files() {
    curl -fsSL --max-time 300 -A "$PLEBS_UA" "https://archive.org/metadata/$1" | python3 -c "
import json, sys
d = json.load(sys.stdin)
print('HOST', d['d1'] or d['server'], d['dir'])
for f in sorted(d['files'], key=lambda x: x['name']):
    if f['name'].endswith('.tar.gz'):
        print(f['name'], f['size'])"
}
