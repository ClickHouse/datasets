#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# Loads hits_v1, visits_v1 and hits_100m_obfuscated_v1 from datasets.clickhouse.com (server-side).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
full_load metrica_hits   "SELECT * FROM url('https://datasets.clickhouse.com/hits/tsv/hits_v1.tsv.xz', 'TSV', '$(ch_query "SELECT arrayStringConcat(groupArray(name || ' ' || type), ', ') FROM system.columns WHERE database = '$DB' AND table = 'metrica_hits' AND default_kind = ''")')" --max_insert_block_size 100000
log "metrica_hits: $(table_rows metrica_hits) rows"
full_load metrica_visits "SELECT * FROM url('https://datasets.clickhouse.com/visits/tsv/visits_v1.tsv.xz', 'TSV', '$(ch_query "SELECT arrayStringConcat(groupArray(name || ' ' || type), ', ') FROM system.columns WHERE database = '$DB' AND table = 'metrica_visits' AND default_kind = ''")')" --max_insert_block_size 100000
log "metrica_visits: $(table_rows metrica_visits) rows"
full_load metrica_hits_100m "SELECT * FROM url('https://datasets.clickhouse.com/hits/tsv/hits_100m_obfuscated_v1.tsv.xz', 'TSV', '$(ch_query "SELECT arrayStringConcat(groupArray(name || ' ' || type), ', ') FROM system.columns WHERE database = '$DB' AND table = 'metrica_hits_100m' AND default_kind = ''")')" --max_insert_block_size 100000
log "metrica_hits_100m: $(table_rows metrica_hits_100m) rows"
