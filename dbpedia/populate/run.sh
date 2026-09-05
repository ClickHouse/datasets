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
    ch_query "INSERT INTO \`$DB\`.\`$s\` SELECT _id, title, text, \"text-embedding-3-large-1536-embedding\" FROM url('$BASE/$i.parquet') SETTINGS max_http_get_redirects = 5, enable_url_encoding = 0"
done
ch_query "OPTIMIZE TABLE \`$DB\`.\`$s\` FINAL"
replace_from_staging dbpedia "$s"
log "done: $(table_rows dbpedia) rows"
