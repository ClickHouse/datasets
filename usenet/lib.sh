# The UTZOO Usenet archive, 1982-1991.
# https://archive.org/details/utzoo-squashed-fs
#
# 2,084,974 articles off the 141 magnetic tapes Henry Spencer kept at the University of
# Toronto's Department of Zoology - the only surviving record of Usenet's first decade.
# Distributed as a 1.65 GB squashfs image, 11 GB unpacked.
#
# A SQUASHFS, NOT AN ARCHIVE FORMAT ANYTHING STREAMS. There is no way to walk it a file at a
# time the way tarfile walks the Enron tarball, so it is unpacked to disk and walked there -
# 2.1 million files and 11 GB, which is why populate needs the room and cleans up after itself.
#
# THE UPLOAD'S DESCRIPTION IS A JOKE. The item is titled "NOT the UtZoo usenet archive" and the
# description reads "This is absolutely *NOT* the utzoo usenet archive with articles from 1981
# to 1991. I certainly didn't unpack them all and create a squishfs filesystem". It is, and they
# did; the disclaimer is about the copyright position described in usenet_articles.sql.
#
# NO UPDATE SCRIPT. The tapes stopped in 1991 and were read once. See update/README.md.

USENET_URL="${USENET_URL:-https://archive.org/download/utzoo-squashed-fs/utzoo.sqsh}"

# usenet_load <squashfs image>
usenet_load() {
    local img="$1" dir="$WORK_DIR/unpacked" tsv="$WORK_DIR/articles.tsv" stats="$WORK_DIR/tapes.tsv"
    local log_stats="$WORK_DIR/convert.log" tapes articles loaded undated nomid s rows

    rm -rf "$dir"; mkdir -p "$dir"
    log "unpacking $(numfmt --to=iec "$(stat -c%s "$img")") of squashfs"
    unsquashfs -q -d "$dir" "$img" >/dev/null 2>&1 || die "could not unpack the image"

    log "parsing the articles"
    python3 "$DATASET_DIR/convert.py" "$dir" "$tsv" "$stats" 2> "$log_stats" \
        || { rm -rf "$dir" "$tsv"; die "the conversion failed: $(tail -2 "$log_stats")"; }
    rm -rf "$dir"
    read -r tapes articles loaded undated nomid <<<"$(sed -nE 's/.*tapes=([0-9]+) articles=([0-9]+) loaded=([0-9]+) undated=([0-9]+) no_message_id=([0-9]+).*/\1 \2 \3 \4 \5/p' "$log_stats" | tail -1)"
    [ "${articles:-0}" -gt 1500000 ] || { rm -f "$tsv"; die "only ${articles:-0} articles found; this is not the archive this expects"; }
    log "$(printf "%'d" "$tapes") tapes, $(printf "%'d" "$articles") articles, $(printf "%'d" "$undated") undated"

    s="$(create_staging usenet_articles)"
    if ! ch_insert_file "$s" "$tsv" TSV --input_format_null_as_default 0; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -f "$tsv" "$stats"; die "the insert failed"
    fi
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
    rm -f "$tsv"
    if [ "${rows:-0}" != "${loaded:-0}" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -f "$stats"
        die "the converter wrote $loaded articles but $rows rows were inserted"
    fi
    replace_from_staging usenet_articles "$s"

    # The per-tape ledger comes straight from the converter's own tally. The stats file has the
    # five counted columns and the table has six, so it is read through a SELECT that supplies
    # loaded_at rather than streamed in as TSV, which would misalign on the missing column.
    s="$(create_staging usenet_tapes)"
    ch_insert_local "$s" "
        SELECT tape, articles, rows_loaded, undated, no_message_id, now() AS loaded_at
        FROM file('$stats', TSV,
                  'tape String, articles UInt64, rows_loaded UInt64, undated UInt64, no_message_id UInt64')" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -f "$stats"; die "the tape ledger insert failed"; }
    replace_from_staging usenet_tapes "$s"
    rm -f "$stats"
    log "usenet_articles: $(printf "%'d" "$rows") articles from $(table_rows usenet_tapes) tapes"
}

################################################################################
# The text Usenet spool, 2003-2021
#
# https://archive.org/search?query=identifier%3Atextusenet-backup_*
#
# Thirty Internet Archive items, 1,914 gzipped tarballs, 0.98 TB, uploaded in 2022 by the
# operator of a news server: one tarball per top-level hierarchy, each the server's spool
# directory for it. About a billion articles - five hundred times the UTZOO tapes - and no
# overlap with them at all, so the two tables between them cover 1982-1991 and 2003-2021.
#
# LOADED A TARBALL AT A TIME, AND APPENDED. 0.98 TB will not be downloaded in one sitting
# without something going wrong, so every tarball is its own unit: downloaded, parsed into
# a staging table, moved into usenet_text_articles, written to the usenet_text_tarballs
# ledger, deleted. Re-running picks up from the ledger. Nothing is ever reloaded whole -
# a replace would mean cloning a billion rows' worth of objects on R2 (see
# replace_from_staging in lib/common.sh), which is why the ledger exists at all.
#
# RESOLVE THE REDIRECT BEFORE DOWNLOADING. archive.org/download/<item>/<file> is a 302 to the
# node that actually holds the item. Fetching the redirecting URL gets about 3 MB/s and aria2c
# will not open a second connection to it at all; fetching the node URL that the Location
# header names, with eight connections, measured 101 MB/s on rec.tar.gz. That is the
# difference between three hours and two weeks for this archive.
################################################################################

USENET_TEXT_ITEMS_URL="${USENET_TEXT_ITEMS_URL:-https://archive.org/advancedsearch.php?q=identifier%3Atextusenet-backup_%2A&fl%5B%5D=identifier&rows=200&output=json}"
# Connections per tarball. Eight saturates the link; the Archive is a donation-funded
# nonprofit and only ever has one tarball of ours in flight, so this does not go up.
USENET_TEXT_CONNS="${USENET_TEXT_CONNS:-8}"
# Identify the client. This is a donation-funded archive and a terabyte is a lot to ask of
# it; the least a long download can do is say who it is and how to get it stopped.
USENET_TEXT_UA="${USENET_TEXT_UA:-ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)}"
# Below this, one curl is cheaper than resolving the redirect and starting aria2c.
USENET_TEXT_ARIA_MIN="${USENET_TEXT_ARIA_MIN:-52428800}"              # 50 MiB
# Rows per RowBinary chunk, and the size at which one is closed early. Each chunk is inserted
# and deleted as the converter finishes it, so these set the disk the parse needs - about
# 2.8 KB a row on average, so 4 M rows is roughly 11 GB.
#
# THE BYTE CAP IS NOT BELT AND BRACES. `su.*` averages 175 KiB an article, not 2.8 KB, and at
# that size 4 M rows is a 700 GB chunk file.
USENET_TEXT_CHUNK_ROWS="${USENET_TEXT_CHUNK_ROWS:-4000000}"
USENET_TEXT_CHUNK_BYTES="${USENET_TEXT_CHUNK_BYTES:-8589934592}"      # 8 GiB
# Rows in one block of an INSERT. clickhouse-client parses the input itself and forms blocks
# by ROW COUNT, so the default 1,048,576 is a block of 175,000 * 1,048,576 bytes = 175 GiB on a
# hierarchy like `su.*` - which is how the client came to be OOM-killed at 181 GB of RSS
# loading 24hoursupport.tar.gz. 16,384 rows is 46 MB of average articles and 2.8 GB of
# su-sized ones; the server squashes the small blocks back together (min_insert_block_size_*)
# so the parts are no different.
USENET_TEXT_INSERT_BLOCK="${USENET_TEXT_INSERT_BLOCK:-16384}"
# Completed-but-not-yet-inserted chunks the converter may get ahead by. It parses about twice
# as fast as the insert drains, and nothing else makes it wait - one short line goes down the
# pipe per chunk - so without this it runs hundreds of gigabytes ahead and fills the disk.
# Three chunks is at most 24 GiB of them waiting.
export USENET_TEXT_MAX_PENDING_CHUNKS="${USENET_TEXT_MAX_PENDING_CHUNKS:-3}"
# How much goes into one staging table before it is moved across. A batch is downloaded whole
# before it is parsed, so this is also the disk the downloads need; anything bigger than it is
# a batch on its own.
USENET_TEXT_BATCH_BYTES="${USENET_TEXT_BATCH_BYTES:-4294967296}"      # 4 GiB
USENET_TEXT_BATCH_FILES="${USENET_TEXT_BATCH_FILES:-200}"

# usenet_text_inventory <dest tsv>
# item \t tarball \t size \t d1 \t d2 \t dir, for every .tar.gz. Cached: this is
# thirty metadata requests and the items have not changed since 2022.
usenet_text_inventory() {
    local dest="$1"
    [ -s "$dest" ] && { log "inventory: $(wc -l < "$dest") tarballs (cached)"; return 0; }
    log "listing the textusenet-backup items"
    curl -fsS --retry 10 --retry-delay 5 --retry-all-errors --max-time 300 "$USENET_TEXT_ITEMS_URL" \
        | python3 "$DATASET_DIR/text_inventory.py" > "$dest.tmp" || { rm -f "$dest.tmp"; die "could not list the items"; }
    [ "$(wc -l < "$dest.tmp")" -gt 1000 ] || { rm -f "$dest.tmp"; die "only $(wc -l < "$dest.tmp") tarballs found; expected about 1,914"; }
    mv "$dest.tmp" "$dest"
    log "inventory: $(wc -l < "$dest") tarballs, $(numfmt --to=iec "$(awk -F'\t' '{s+=$3} END{print s}' "$dest")")"
}

# usenet_text_fetch <tarball> <dest> <bytes> <d1> <d2> <dir>
# curl for the small ones, aria2c for the big ones; the second mirror if the first will not
# answer. Both guard against a connection that opens and then stalls, which is the usual way
# one of these fails - without the speed guard curl sits on it until --max-time.
usenet_text_fetch() {
    local tarball="$1" dest="$2" want="$3" d1="$4" d2="$5" dir="$6" host url got
    [ -s "$dest" ] && [ "$(stat -c%s "$dest")" = "$want" ] && return 0
    for host in "$d1" "$d2"; do
        url="https://$host$dir/$tarball"
        if [ "$want" -lt "$USENET_TEXT_ARIA_MIN" ]; then
            curl -fsSL --retry 5 --retry-delay 5 --retry-all-errors \
                 --connect-timeout 30 --speed-limit 2000 --speed-time 60 --max-time 1800 \
                 -A "$USENET_TEXT_UA" -o "$dest" "$url" || { rm -f "$dest"; continue; }
        else
            aria2c -x "$USENET_TEXT_CONNS" -s "$USENET_TEXT_CONNS" -k 50M --continue=true \
                   --max-tries=5 --retry-wait=10 --timeout=60 --connect-timeout=30 \
                   --lowest-speed-limit=100K --console-log-level=error \
                   --file-allocation=none --summary-interval=0 --allow-overwrite=false \
                   -U "$USENET_TEXT_UA" -d "$(dirname "$dest")" -o "$(basename "$dest")" "$url" >/dev/null \
                || { rm -f "$dest" "$dest.aria2"; continue; }
        fi
        got="$(stat -c%s "$dest" 2>/dev/null || echo 0)"
        [ "$got" = "$want" ] && return 0
        warn "$tarball: $host gave $got bytes, the item says $want"
        rm -f "$dest"
    done
    return 1
}

# usenet_text_download_batch <batch file>
# Fetches every tarball a batch names. Returns non-zero if any of them could not be got.
usenet_text_download_batch() {
    local batch="$1" item tarball size d1 d2 dir ok=0
    while IFS=$'\t' read -r item tarball size d1 d2 dir; do
        usenet_text_fetch "$tarball" "$WORK_DIR/dl/$tarball" "$size" "$d1" "$d2" "$dir" || ok=1
    done < "$batch"
    return "$ok"
}

# usenet_text_load_batch <batch file>
# Parses every tarball in the batch into ONE staging table and moves the lot across in a
# single append, then writes one ledger row per tarball.
#
# BATCHED BECAUSE THE SWAP COSTS MORE THAN THE DATA. A staging table, a compaction, a MOVE
# PARTITION and a drop is about ten seconds of R2 round trips whatever is in it, and 1,705 of
# these 1,914 tarballs are under 10 MB - together barely a gigabyte. One at a time that is
# five hours of waiting on object storage to move a rounding error; batched it is minutes.
# The big hierarchies are a batch of one, which is what they would have been anyway.
usenet_text_load_batch() {
    local batch="$1" stage item tarball size d1 d2 dir hier articles undated chunk before after
    local chunks tally values=() n=0
    stage="$(create_staging usenet_text_articles)"
    while IFS=$'\t' read -r item tarball size d1 d2 dir; do
        hier="${tarball%.tar.gz}"
        chunks="$WORK_DIR/chunks/$hier"; tally="$WORK_DIR/chunks/$hier.tally"
        rm -rf "$chunks"; mkdir -p "$chunks"
        before="$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\`")"
        # The converter prints each chunk as it finishes it, so the insert of one overlaps the
        # parse of the next and only a chunk or two is ever on the disk at a time.
        if ! python3 "$DATASET_DIR/text_convert.py" "$WORK_DIR/dl/$tarball" "$hier" "$chunks" \
                     "$USENET_TEXT_CHUNK_ROWS" "$USENET_TEXT_CHUNK_BYTES" 2>"$tally" \
             | while read -r chunk; do
                   ch_insert_file "$stage" "$chunk" RowBinary \
                       --max_insert_block_size="$USENET_TEXT_INSERT_BLOCK" || exit 1
                   rm -f "$chunk"
               done
        then
            warn "$tarball: the conversion or insert failed"
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; rm -rf "$chunks" "$tally"; return 1
        fi
        read -r articles undated <<<"$(sed -nE 's/.*articles=([0-9]+).*undated=([0-9]+).*/\1 \2/p' "$tally" | tail -1)"
        after="$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\`")"
        if [ "$((after - before))" != "${articles:-x}" ]; then
            warn "$tarball: the converter read ${articles:-?} articles but $((after - before)) rows arrived"
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; rm -rf "$chunks" "$tally"; return 1
        fi
        rm -rf "$chunks" "$tally"; rm -f "$WORK_DIR/dl/$tarball"
        values+=("('$item', '$tarball', '$hier', $size, $articles, $undated, now())")
        n=$((n + 1))
        [ "$articles" = 0 ] || log "  $tarball: $(printf "%'d" "$articles") articles"
    done < "$batch"
    [ "$n" -gt 0 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; return 0; }
    append_from_staging usenet_text_articles "$stage"
    ch_query "INSERT INTO \`$DB\`.\`usenet_text_tarballs\` VALUES $(IFS=,; echo "${values[*]}")"
    cut -f1,2 "$batch" | tr '\t' '/' >> "$WORK_DIR/loaded.txt"
}

# usenet_text_load
# Walks the inventory smallest first, skipping what the ledger already has, in batches.
# Restartable at any point: a batch that fails leaves its staging table dropped and its
# tarballs unrecorded, and the next run picks them up again.
usenet_text_load() {
    local inv="$WORK_DIR/inventory.tsv" pending="$WORK_DIR/pending.tsv"
    local batch="$WORK_DIR/batch.tsv" nextb="$WORK_DIR/batch.next.tsv"
    local item tarball size d1 d2 dir sum=0 n=0 batches=0 failed=0
    usenet_text_inventory "$inv"
    mkdir -p "$WORK_DIR/dl" "$WORK_DIR/chunks"
    ch_query "SELECT item || '/' || tarball FROM \`$DB\`.\`usenet_text_tarballs\`" > "$WORK_DIR/loaded.txt"
    awk -F'\t' 'NR==FNR{d[$0];next} !(($1"/"$2) in d)' "$WORK_DIR/loaded.txt" "$inv" > "$pending"
    log "$(wc -l < "$WORK_DIR/loaded.txt") of $(wc -l < "$inv") tarballs already loaded, $(wc -l < "$pending") to go ($(numfmt --to=iec "$(awk -F'\t' '{s+=$3} END{print s+0}' "$pending")"))"
    [ -s "$pending" ] || return 0

    : > "$batch"
    while IFS=$'\t' read -r item tarball size d1 d2 dir; do
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$item" "$tarball" "$size" "$d1" "$d2" "$dir" >> "$batch"
        sum=$((sum + size)); n=$((n + 1))
        if [ "$sum" -ge "$USENET_TEXT_BATCH_BYTES" ] || [ "$n" -ge "$USENET_TEXT_BATCH_FILES" ]; then
            usenet_text_run_batch "$batch" || failed=$((failed + 1))
            batches=$((batches + 1)); : > "$batch"; sum=0; n=0
        fi
    done < "$pending"
    [ "$n" = 0 ] || { usenet_text_run_batch "$batch" || failed=$((failed + 1)); batches=$((batches + 1)); }

    log "usenet_text_articles: $(printf "%'d" "$(table_rows usenet_text_articles)") articles from $(table_rows usenet_text_tarballs) tarballs"
    [ "$failed" = 0 ] || { warn "$failed of $batches batches failed; re-run populate to retry them"; return 1; }
}

# usenet_text_run_batch <batch file>   download, then load
usenet_text_run_batch() {
    local batch="$1" bytes
    bytes="$(awk -F'\t' '{s+=$3} END{print s+0}' "$batch")"
    log "batch: $(wc -l < "$batch") tarball(s), $(numfmt --to=iec "$bytes") - $(cut -f2 "$batch" | tr '\n' ' ' | cut -c1-100)"
    usenet_text_download_batch "$batch" || { warn "batch: not every tarball downloaded; it will be retried"; return 1; }
    usenet_text_load_batch "$batch"
}
