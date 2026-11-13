# dino10b: ten billion DINOv2 patch descriptors from Meta's public bucket.
#
# 10.3 TB in fifty chunks of 200 GB, plus a 99-million training split, a hundred thousand
# queries and sixteen ground-truth files. Nothing here is clever; the whole job is moving ten
# terabytes and giving every vector the right id.
#
#   DINO_BASE=https://dl.fbaipublicfiles.com/large_objects/dino_vitl_10B
#   DINO_CONN=16     aria2c connections per file; one stream gets 50 MB/s, sixteen get far more
#   DINO_CHUNKS=50   how many of the fifty base chunks to load
#   DINO_SKIP_BASE=1 queries, ground truth and training split only

DINO_BASE="${DINO_BASE:-https://dl.fbaipublicfiles.com/large_objects/dino_vitl_10B}"
DINO_CONN="${DINO_CONN:-16}"
DINO_CHUNKS="${DINO_CHUNKS:-50}"
DINO_PER_CHUNK=200000000

dino_build() { gcc -O2 -o "$WORK_DIR/bvecs2rb" "$DATASET_DIR/bvecs2rb.c"; }

# dino_loaded <file>   has the ledger got it?
dino_loaded() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.dino10b_files FINAL WHERE file = '$1' AND vectors > 0")" != 0 ]
}

# dino_fetch <relative path> -> prints the local path
# aria2c, not curl: the bucket serves one stream at 50 MB/s and sixteen at several hundred, and
# a 200 GB chunk is the difference between an hour and most of a day.
dino_fetch() {
    local rel="$1" out="$WORK_DIR/$(basename "$1")"
    if [ ! -s "$out" ]; then
        aria2c --quiet --continue=true --max-connection-per-server="$DINO_CONN" \
               --split="$DINO_CONN" --max-tries=20 --retry-wait=15 --timeout=120 \
               --user-agent="ClickHouse public datasets (datasets@clickhouse.com)" \
               --dir="$WORK_DIR" --out="$(basename "$1")" "$DINO_BASE/$rel" >&2 || return 1
    fi
    echo "$out"
}

# dino_load_bvecs <relative path> <table> <first id> <32|64>
# Streams one .bvecs file through the converter and into the table, then deletes it. The id is
# positional: a chunk's first vector is chunk_index * 200,000,000, which is why the chunks must
# not be loaded out of order with a changed DINO_PER_CHUNK.
dino_load_bvecs() {
    local rel="$1" table="$2" first="$3" width="${4:-64}" path n bytes
    dino_loaded "$rel" && { log "$rel: already loaded"; return 0; }
    path="$(dino_fetch "$rel")" || die "$rel: download failed"
    bytes="$(stat -c %s "$path")"

    # Undo a half-finished attempt before starting. An insert of 200 million rows runs for
    # twenty-five minutes and the server can go away inside that window - glibc was upgraded by
    # unattended-upgrades on 2026-11-13 and the libc6 postinst restarted ClickHouse mid-chunk,
    # leaving 120 million rows of chunk 5 in the table with no ledger row to show for them. A
    # rerun would then have loaded the chunk again on top of its own debris.
    #
    # drop_parts_of is the usual tool and is not enough here: twenty-five minutes is long
    # enough for the new parts to have merged into older ones, and then there are no parts to
    # drop. The ids make it easy instead - a chunk owns exactly [first, first + n), so anything
    # at or above `first` that is not in the ledger is wreckage. A lightweight delete marks it
    # and merges reclaim it.
    local stale
    stale="$(ch_query "SELECT count() FROM \`$DB\`.\`$table\` WHERE id >= $first")"
    if [ "${stale:-0}" != 0 ]; then
        log "$rel: $stale rows at or above id $first from an interrupted attempt; removing them"
        ch_query "DELETE FROM \`$DB\`.\`$table\` WHERE id >= $first" --mutations_sync 2
    fi

    log "$rel: $(numfmt --to=iec "$bytes"), loading from id $first"
    "$WORK_DIR/bvecs2rb" "$first" "$width" < "$path" 2>"$WORK_DIR/n" \
        | ch --max_insert_block_size 100000 --min_insert_block_size_bytes 1000000000 \
             --min_insert_block_size_rows 1000000 --max_memory_usage 50000000000 \
             --query "INSERT INTO \`$DB\`.\`$table\` FORMAT RowBinary" \
        || die "$rel: insert failed"
    n="$(cat "$WORK_DIR/n")"
    rm -f "$path" "$WORK_DIR/n"
    ch_query "INSERT INTO \`$DB\`.dino10b_files (file, target, first_id, vectors, bytes)
              VALUES ('$rel', '$table', $first, $n, $bytes)"
    log "$rel: $n vectors"
}

# dino_ground_truth - the sixteen .npy files, each 100,000 x 10 int64
dino_ground_truth() {
    local s path
    local -a sizes=(100000 200000 500000 1000000 2000000 5000000 10000000 20000000
                    50000000 100000000 200000000 500000000 1000000000 2000000000
                    5000000000 10000000000)
    local st; st="$(create_staging dino10b_ground_truth)"
    for s in "${sizes[@]}"; do
        path="$(dino_fetch "gts/gts_dino_patch_${s}_k10.npy")" || die "ground truth $s: download failed"
        # 2>/dev/null: npy2rb reports its row count on stderr and sixteen bare numbers in
        # the log are noise rather than information; the ledger row below is the record.
        python3 "$DATASET_DIR/npy2rb.py" "$path" "$s" 2>/dev/null \
            | ch --query "INSERT INTO \`$DB\`.\`$st\` FORMAT RowBinary" \
            || die "ground truth $s: insert failed"
        ch_query "INSERT INTO \`$DB\`.dino10b_files (file, target, first_id, vectors, bytes)
                  VALUES ('gts/gts_dino_patch_${s}_k10.npy', 'dino10b_ground_truth', $s, 1000000, $(stat -c %s "$path"))"
        rm -f "$path"
    done
    replace_from_staging dino10b_ground_truth "$st"
}
