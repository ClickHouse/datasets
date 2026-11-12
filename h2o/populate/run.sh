#!/usr/bin/env bash
# runner: machine
# cpu: 32
# memory: 192G
# disk: 400G
# mode: once
# timeout: 48h
# Generates the five active groupby datasets of the db-benchmark with the benchmark's own R
# script and loads them. Nothing is downloaded except the generator: no copy of these CSVs is
# published anywhere.
#
#   H2O_MEM_GB=150   address-space cap for the R process (see lib.sh)
#   H2O_THREADS=16   data.table threads
#   H2O_ONLY=...     space-separated subset of the dataset names, for a smoke test
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse git R data.table
create_tables

REV="$(h2o_checkout)"
log "db-benchmark at $REV"

# N K NAs sorted nullable - exactly the five rows of the benchmark's own _control/data.csv that
# are marked active. Everything smaller was retired when the benchmark moved to 1e9 only.
SETS=(
# Cheapest first. The K=2 variant is last because it is the expensive one to generate: id3
# draws from N/K distinct strings, so at K=2 the generator has to build five hundred million
# of them before it can sample, where at K=100 it builds ten million.
    "1e9 1e2 0 0 0"
    "1e9 1e1 0 0 0"
    "1e9 1e2 0 1 0"
    "1e9 1e2 5 0 1"
    "1e9 2e0 0 0 0"
)

for spec in "${SETS[@]}"; do
    read -r n k nas srt nullable <<<"$spec"
    name="G1_${n}_${k}_${nas}_${srt}"
    table="h2o_g1_${n}_${k}_${nas}_${srt}"
    if [ -n "${H2O_ONLY:-}" ] && [[ " $H2O_ONLY " != *" $name "* ]]; then continue; fi
    if [ "$(table_rows "$table")" -ge 1000000000 ]; then log "$table: already loaded"; continue; fi

    h2o_generate "$n" "$k" "$nas" "$srt"
    csv="$WORK_DIR/db-benchmark/$(h2o_csv_name "$n" "$k" "$nas" "$srt")"
    bytes="$(stat -c %s "$csv")"

    log "loading $table from $(numfmt --to=iec "$bytes")"
    h2o_load "$table" "$csv" "$nullable"
    rows="$(table_rows "$table")"
    log "$table: $rows rows"

    h2o_ledger "$table" "$name" "$rows" "$(printf '%.0f' "$k")" "$nas" "$srt" "$REV" "$bytes"
    # 50 GB a piece and deterministic from the seed; keeping them would cost a quarter of a
    # terabyte to save four minutes of regeneration.
    rm -f "$csv" "$csv.done"
done

log "done: $(ch_query "SELECT count() FROM \`$DB\`.h2o_datasets FINAL") datasets"
