#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 300G
# mode: once
# timeout: 240h
# Downloads the 410 (image embedding npy, text embedding npy, metadata parquet) triples, joins them by row position
# with clickhouse-local (Npy input format) and inserts them. Resumable: files whose ids are present are skipped.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse aws wget
create_tables
BASE="https://deploy.laion.ai/8f83b608504d46bb81708ec86e912220/embeddings"
cd "$WORK_DIR"
for i in $(seq 0 409); do
    [ "$(ch_query "SELECT count() FROM \`$DB\`.laion_400m WHERE id = $i * 10000000")" = 0 ] || continue
    log "file $i"
    fetch "$BASE/img_emb/img_emb_$i.npy" "img_emb_$i.npy"
    fetch "$BASE/text_emb/text_emb_$i.npy" "text_emb_$i.npy"
    fetch "$BASE/metadata/metadata_$i.parquet" "metadata_$i.parquet"
    ch_insert_local laion_400m "
        SELECT $i * 10000000 + m.n AS id, m.url, m.caption, m.NSFW, m.similarity, ie.array AS image_embedding, te.array AS text_embedding
        FROM (SELECT rowNumberInAllBlocks() AS n, url, caption, NSFW, toFloat32(similarity) AS similarity FROM file('metadata_$i.parquet', Parquet, 'url String, caption String, NSFW String, similarity Float64')) AS m
        JOIN (SELECT rowNumberInAllBlocks() AS n, array FROM file('img_emb_$i.npy', Npy, 'array Array(Float32)')) AS ie ON m.n = ie.n
        JOIN (SELECT rowNumberInAllBlocks() AS n, array FROM file('text_emb_$i.npy', Npy, 'array Array(Float32)')) AS te ON m.n = te.n" \
        --max_threads 1 --input_format_parallel_parsing 0 --max_block_size 65536 --input_format_null_as_default 1
    rm -f "img_emb_$i.npy" "text_emb_$i.npy" "metadata_$i.parquet"
done
log "done: $(table_rows laion_400m) rows"
