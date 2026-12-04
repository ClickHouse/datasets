#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# Loads every MovieLens release GroupLens publishes - ml-100k through ml-32m and ml-latest -
# into seven tables, each rebuilt in full through a staging table and swapped in.
#
#   ML_RELEASES='ml-100k ml-1m'   only these releases (smoke tests; the swap then replaces the
#                                  tables with just them)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables

ml_fetch_ca
for r in $ML_RELEASES; do ml_fetch "$r"; done
for e in movies links users ratings tags genome_tags genome_scores; do ml_load "$e"; done
ml_fetch ml-20m-youtube
ml_load_trailers
log "done: $(printf "%'d" "$(table_rows movielens_ratings)") ratings across $(ch_query "SELECT uniqExact(release) FROM \`$DB\`.movielens_ratings") releases"
