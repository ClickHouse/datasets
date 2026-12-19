#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 14d
# Loads LAION-400M as cleaned in Re-LAION (laion/relaion400m), with the original release's CLIP embeddings joined by (url, caption, key); rows the cleaning removed are never written.
#
# WHY TWO SOURCES. LAION withdrew LAION-400M in December 2023 after links to suspected child sexual
# abuse material were found in it, and in 2024 published laion/relaion400m on Hugging Face (gated:
# HF_TOKEN must belong to an account that accepted LAION's conditions) - the same rows less those
# links, as metadata only. The embeddings exist only in the original release, which deploy.laion.ai
# still serves: 410 triples of metadata_<i>.parquet, img_emb_<i>.npy and text_emb_<i>.npy whose
# rows correspond by position. So the cleaned release decides which rows exist, and the original
# supplies the embeddings at their position.
#
# THE MATCH. relaion400m has no shard_id, and its key is the row within a 10,000-image shard, so
# (url, caption, key) is what identifies a row in both. For file 0, all 887,150 matched rows agree
# with relaion400m on every other column too. relaion400m's repeats and its rows the original does
# not have are described at step 4.
#
# MEMORY. The 361 M triples are hashed (sipHash128) into $WORK_DIR/keep_<p>.native, split eight
# ways by key % 8: one query holding all of them peaked at 27.6 GB, one eighth is ~3 GB. Each file
# then finds its kept row numbers from the metadata alone, one shard at a time, and reads the
# embeddings once, filtered by that list. Everything runs in clickhouse-local, off the writer.
#
# REPEATABLE. A file's insert carries the deduplication token laion_400m:<file> and its blocks are
# cut the same way every time (one thread, order preserved), so running it again after a failure
# adds only what is missing. The ledger row is written after the insert.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/hf-import.sh"
ensure_prereqs clickhouse curl wget python3
[ -n "${HF_TOKEN:-}" ] || die "HF_TOKEN is not set; laion/relaion400m is gated"
create_tables
ch_query "ALTER TABLE \`$DB\`.laion_400m MODIFY SETTING non_replicated_deduplication_window = 100000"
ch_query "ALTER TABLE \`$DB\`.laion_400m MODIFY SETTING min_bytes_for_full_part_storage = 1073741824"

BASE="https://deploy.laion.ai/8f83b608504d46bb81708ec86e912220/embeddings"
FILES=410
SHARDS=8
HF_REPO=laion/relaion400m
HF_REVISION="${LAION_RELAION_REVISION:-2bf7009eb1967520f9cc5127d858cd3e39427b3e}"
HF_FILES='^part-[0-9]{5}-[0-9a-f-]+-c000\.snappy\.parquet$'
HF_PLAN="$STATE_DIR/relaion-files.txt"
HF_DST=laion_400m
REL_DIR="$WORK_DIR/relaion"
# The same settings everywhere a row number is taken: one thread, file order.
ORDERED=(--max_threads 1 --max_parsing_threads 1 --input_format_parallel_parsing 0 --input_format_parquet_preserve_order 1)
# The row's identity, from columns named and typed the same in both sources.
TRIPLE="sipHash128(url, ifNull(caption, ''), key)"
# Everything a row carries but the embeddings, for comparing the table with relaion400m as a whole.
ROW_HASH="sipHash64(toString(tuple(url, caption, toUInt16(key), NSFW, toFloat32(similarity), LICENSE, toUInt32(original_width), toUInt32(original_height))))"
ROW_SUM="sumWithOverflow($ROW_HASH)"

# 1. The cleaned release on local disk: 128 files, 45 GB, kept until the load is verified.
fetch_relaion() {
    local path="$1" url
    [ -s "$REL_DIR/$path" ] && return 0
    url="$(hf_resolve "$path")" || { warn "relaion400m $path: could not resolve"; return 1; }
    curl -sSf --retry 5 --retry-delay 10 -o "$REL_DIR/$path.part" "$url" || { rm -f "$REL_DIR/$path.part"; warn "relaion400m $path: download failed"; return 1; }
    ch_local --query "SELECT count() FROM file('$REL_DIR/$path.part', Parquet)" >/dev/null || { rm -f "$REL_DIR/$path.part"; warn "relaion400m $path: not readable"; return 1; }
    mv "$REL_DIR/$path.part" "$REL_DIR/$path"
}

if [ ! -s "$STATE_DIR/relaion-rows" ]; then
    hf_plan
    mkdir -p "$REL_DIR"
    while IFS= read -r path; do
        while [ "$(jobs -rp | wc -l)" -ge 8 ]; do wait -n || true; done
        fetch_relaion "$path" &
    done < "$HF_PLAN"
    wait
    [ "$(ls "$REL_DIR" | grep -c '\.parquet$')" = "$(wc -l < "$HF_PLAN")" ] || die "not every relaion400m file downloaded; re-run to continue"
    # 2. The keep sets, and the cleaned release's count and row checksum for the final comparison.
    for p in $(seq 0 $((SHARDS - 1))); do
        ch_local --query "SELECT $TRIPLE AS h FROM file('$REL_DIR/*.parquet', Parquet, 'url String, caption Nullable(String), key Int64')
                          WHERE key % $SHARDS = $p INTO OUTFILE '$WORK_DIR/keep_$p.native' TRUNCATE FORMAT Native" \
            || die "could not build keep set $p"
    done
    ch_local --query "SELECT count(), $ROW_SUM FROM file('$REL_DIR/*.parquet', Parquet) FORMAT TSV" > "$STATE_DIR/relaion-rows.tmp" \
        || die "could not count relaion400m"
    mv "$STATE_DIR/relaion-rows.tmp" "$STATE_DIR/relaion-rows"
    log "relaion400m: $(cut -f1 "$STATE_DIR/relaion-rows") rows, keep sets built"
fi

# 3. One original file.
load_file() {
    local i="$1" d="$WORK_DIR/orig/$1" rows n_img n_txt kept p
    [ "$(ch_query "SELECT count() FROM \`$DB\`.laion_400m_files WHERE file = $i")" = 0 ] || return 0
    mkdir -p "$d"
    fetch "$BASE/metadata/metadata_$i.parquet" "$d/metadata.parquet" || { warn "file $i: metadata download failed"; return 1; }
    fetch "$BASE/img_emb/img_emb_$i.npy" "$d/img.npy" || { warn "file $i: image embeddings download failed"; return 1; }
    fetch "$BASE/text_emb/text_emb_$i.npy" "$d/text.npy" || { warn "file $i: text embeddings download failed"; return 1; }
    rows="$(ch_local --query "SELECT count() FROM file('$d/metadata.parquet', Parquet)")" || return 1
    n_img="$(ch_local --query "SELECT count() FROM file('$d/img.npy', Npy, 'array Array(Float32)')")" || return 1
    n_txt="$(ch_local --query "SELECT count() FROM file('$d/text.npy', Npy, 'array Array(Float32)')")" || return 1
    [ "$rows" -gt 0 ] && [ "$rows" = "$n_img" ] && [ "$rows" = "$n_txt" ] \
        || { warn "file $i: metadata has $rows rows, image embeddings $n_img, text embeddings $n_txt"; return 1; }
    : > "$d/kept.tsv"
    for p in $(seq 0 $((SHARDS - 1))); do
        ch_local "${ORDERED[@]}" --query "
            SELECT n FROM (SELECT rowNumberInAllBlocks() AS n, key, $TRIPLE AS h
                           FROM file('$d/metadata.parquet', Parquet, 'url String, caption Nullable(String), key Int64'))
            WHERE key % $SHARDS = $p AND h IN (SELECT h FROM file('$WORK_DIR/keep_$p.native', Native))
            FORMAT TSV" >> "$d/kept.tsv" || { warn "file $i: matching shard $p failed"; return 1; }
    done
    kept="$(wc -l < "$d/kept.tsv")"
    [ "$kept" -gt 0 ] || { warn "file $i: no row matched the cleaned release"; return 1; }
    # Each side is cut down to the kept rows before the join, so the hash tables hold ~0.9 M vectors,
    # not all of them. A hash join keeps the left side's order, so the output is in id order.
    local CH_INSERT_ARGS=(--insert_deduplicate 1 --insert_deduplication_token "laion_400m:$i"
                          --min_insert_block_size_rows 131072 --min_insert_block_size_bytes 0 --max_insert_threads 1)
    local kept_rows="n IN (SELECT n FROM file('$d/kept.tsv', TSV, 'n UInt64'))"
    ch_insert_local laion_400m "
        SELECT $i * 10000000 + m.n AS id, m.url, m.caption, m.NSFW, toFloat32(m.similarity) AS similarity, m.LICENSE,
               accurateCast(m.shard_id, 'UInt32') AS shard_id, accurateCast(m.key, 'UInt16') AS key,
               accurateCast(m.original_width, 'UInt32') AS original_width, accurateCast(m.original_height, 'UInt32') AS original_height,
               ie.array AS image_embedding, te.array AS text_embedding
        FROM (SELECT * FROM (SELECT rowNumberInAllBlocks() AS n, url, caption, NSFW, similarity, LICENSE, shard_id, key, original_width, original_height
                             FROM file('$d/metadata.parquet', Parquet, 'url String, caption Nullable(String), NSFW Nullable(String), similarity Nullable(Float64),
                                       LICENSE Nullable(String), shard_id Int64, key Int64, original_width Int64, original_height Int64'))
              WHERE $kept_rows) AS m
        INNER JOIN (SELECT * FROM (SELECT rowNumberInAllBlocks() AS n, array FROM file('$d/img.npy', Npy, 'array Array(Float32)')) WHERE $kept_rows) AS ie ON m.n = ie.n
        INNER JOIN (SELECT * FROM (SELECT rowNumberInAllBlocks() AS n, array FROM file('$d/text.npy', Npy, 'array Array(Float32)')) WHERE $kept_rows) AS te ON m.n = te.n" \
        "${ORDERED[@]}" --max_block_size 65536 \
        || { warn "file $i: the insert failed; the next attempt adds what is missing"; return 1; }
    ch_query "INSERT INTO \`$DB\`.laion_400m_files (file, rows, kept, loaded_at) VALUES ($i, $rows, $kept, now())" \
        || { warn "file $i: inserted but not recorded; the next run repeats the insert, which adds nothing"; return 1; }
    rm -rf "$d"
    log "file $i: $kept of $rows rows"
}

load_file_retrying() {
    local n
    for n in 1 2 3 4; do
        load_file "$1" && return 0
        warn "file $1: attempt $n failed; retrying in $(( n * 60 )) s"
        sleep $(( n * 60 ))
    done
    return 1
}

# A file named `stop` in the state dir ends the run after the files in flight.
for i in $(seq ${LAION_FIRST_FILE:-0} ${LAION_LAST_FILE:-$((FILES - 1))}); do
    while [ "$(jobs -rp | wc -l)" -ge "${LAION_PARALLEL:-3}" ]; do wait -n || true; done
    [ ! -e "$STATE_DIR/stop" ] || { log "stop file present; not starting more files"; break; }
    ( load_file_retrying "$i" || warn "file $i: gave up after four attempts" ) </dev/null &
done
wait

# 4. Every original file loaded once, and the table is the cleaned release, row for row.
#
# Not count for count: relaion400m is not a set of rows of the original. Measured 2026-12-19 over the
# whole load, its 361,020,613 rows are 360,828,088 distinct with a caption, plus
#   - 177,090 that repeat one of those exactly (the original has each once);
#   - 15,443 with a NULL caption (15,440 with a NULL similarity too), which the original release lacks:
#     of their 15,435 (url, key) pairs one is in its 410 metadata files, with a caption;
#   - and among the captioned, one distinct row the original lacks: a junebridals.com image the
#     original has at key 5123, which relaion400m lists at key 5123 and, twice, at key 9774.
# And the original repeats three rows of content at two positions each, all kept, with their own ids.
# So the table holds 360,828,090 rows, 360,828,087 distinct. What is checked is what matters:
#   - nothing outside the cleaned release: every distinct row of the table is a row of relaion400m;
#   - nothing of it left out but the captioned rows the original lacks (LAION_ABSENT_FROM_ORIGINAL).
# Both are computed in clickhouse-local. A DISTINCT over 361 M hashes on the writer grew past 8 GB
# and was the query the overcommit tracker killed when the server hit its total limit (2026-12-19),
# taking four other sessions' queries with it.
[ -z "${LAION_LAST_FILE:-}" ] || { log "partial run up to file $LAION_LAST_FILE; not verifying"; exit 0; }
files="$(ch_query "SELECT uniqExact(file) FROM \`$DB\`.laion_400m_files")"
[ "$files" = "$FILES" ] || die "$files of $FILES files loaded; re-run to continue"
[ "$(ch_query "SELECT count() - uniqExact(file) FROM \`$DB\`.laion_400m_files")" = 0 ] || die "a file is in the ledger twice"
rows="$(table_rows laion_400m)"
[ "$rows" = "$(ch_query "SELECT sum(kept) FROM \`$DB\`.laion_400m_files")" ] || die "laion_400m holds $rows rows, the ledger disagrees"
ch_local --query "SELECT DISTINCT $ROW_HASH AS h FROM file('$REL_DIR/*.parquet', Parquet) WHERE caption IS NOT NULL
                  INTO OUTFILE '$WORK_DIR/relaion_hashes.native' TRUNCATE FORMAT Native" || die "could not read relaion400m"
# Every row's hash, streamed out (~2.9 GB): nothing is held on the writer. Repeats do not matter to
# either comparison.
ch_query "SELECT $ROW_HASH AS h FROM \`$DB\`.laion_400m FORMAT Native" --max_threads 4 \
    > "$WORK_DIR/table_hashes.native" || die "could not read laion_400m"
outside="$(ch_local --query "SELECT count() FROM file('$WORK_DIR/table_hashes.native', Native) WHERE h NOT IN (SELECT h FROM file('$WORK_DIR/relaion_hashes.native', Native))")" || die "could not compare"
absent="$(ch_local --query "SELECT count() FROM file('$WORK_DIR/relaion_hashes.native', Native) WHERE h NOT IN (SELECT h FROM file('$WORK_DIR/table_hashes.native', Native))")" || die "could not compare"
rm -f "$WORK_DIR/relaion_hashes.native" "$WORK_DIR/table_hashes.native"
[ "$outside" = 0 ] || die "laion_400m has $outside distinct rows that relaion400m does not"
[ "$absent" = "${LAION_ABSENT_FROM_ORIGINAL:-1}" ] || die "$absent captioned rows of relaion400m are not in laion_400m, ${LAION_ABSENT_FROM_ORIGINAL:-1} expected"
log "laion_400m: $(printf "%'d" "$rows") rows, all of them rows of relaion400m, each with both embeddings; $absent captioned row of relaion400m has no original and so is not here"
