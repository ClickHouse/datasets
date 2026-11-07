#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# Loads the 26 Parquet files of Qdrant/dbpedia-entities-openai3-text-embedding-3-large-1536-1M from Hugging Face.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
BASE="https://huggingface.co/api/datasets/Qdrant/dbpedia-entities-openai3-text-embedding-3-large-1536-1M/parquet/default/train"
s="$(create_staging dbpedia)"
for i in $(seq 0 25); do
    log "file $i"
    # The embedding is stored twice. Once as the Array(Float32) the HNSW index is built over,
    # and once as the QBit, which needs the three preprocessing steps from
    # https://presentations.clickhouse.com/2026-embeddings/ - rotate, scale, quantise. The
    # seed is 1 and a query has to use the same one; see the table definition. The cast to
    # Array(Float32) is needed because Parquet hands the column over as Array(Nullable(Float64)),
    # which randomHadamardTransform will not take.
    ch_query "INSERT INTO \`$DB\`.\`$s\`
              SELECT _id, title, text,
                     \"text-embedding-3-large-1536-embedding\",
                     quantizeBFloat16ToInt8(
                         (randomHadamardTransform(
                              \"text-embedding-3-large-1536-embedding\"::Array(Float32), 1)
                          * sqrt(1536))::Array(BFloat16))
              FROM url('$BASE/$i.parquet')
              SETTINGS max_http_get_redirects = 5, enable_url_encoding = 0"
done
ch_query "OPTIMIZE TABLE \`$DB\`.\`$s\` FINAL"
replace_from_staging dbpedia "$s"
log "done: $(table_rows dbpedia) rows"
