#!/usr/bin/env bash
# runner: machine
# cpu: 32
# memory: 128G
# disk: 100G
# mode: once
# timeout: 720h
# Imports planes, planes_sample10 and planes_sample100 from the ClickHouse Cloud service that the
# adsb.exposed pipeline feeds.
#
# The service holds 385 billion rows - the parsed, deduplicated result of every adsb.lol daily and
# ADS-B Exchange monthly since 2022 - and re-deriving that from the JSON traces would take months
# of downloading. `update/run.sh` and `lib.sh` keep the table current from the upstream archives
# once it is here; this is only the initial fill.
#
# **airplanes.live is excluded.** We are not permitted to offer bulk access to it, and it is 226 of
# the 385 billion rows. The other three sources are fine, including the empty one - that is the
# 2022-02-01 to 2024-04-21 archive, loaded before the pipeline recorded a data_source at all.
# 159,063,506,242 rows remain. The filter is a WHERE at the source, so those rows never travel.
#
# Smallest table first. sample100 is an end-to-end check of the schema, the Enum alignment and the
# Morton slicing before the full table commits days to the same code path.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/cloud-import.sh"
ensure_prereqs clickhouse
export CLOUD_PREFIX=ADSB
# The service is fed continuously - about 2,000 rows a second - so the completeness check is
# pinned to a watermark on `time`. See cloud_copy in lib/cloud-import.sh for why it bounds the
# question rather than the copy.
export CLOUD_WATERMARK="${CLOUD_WATERMARK:-time}"
cloud_require
create_tables
mkdir -p "$WORK_DIR"

MORTON='mortonEncode(mercator_x, mercator_y)'
KEEP="data_source != 'airplanes.live'"

# Chunk counts are chosen so a slice is roughly 100-300 million rows: small enough that losing one
# to a dropped connection costs minutes, large enough that the per-slice count queries are noise.
cloud_copy planes_mercator_sample100 planes_sample100 "$MORTON" planes_mercator_sample100 "${ADSB_CHUNKS_SAMPLE100:-16}" "$KEEP"
cloud_copy planes_mercator_sample10  planes_sample10  "$MORTON" planes_mercator_sample10  "${ADSB_CHUNKS_SAMPLE10:-64}"  "$KEEP"
cloud_copy planes_mercator           planes           "$MORTON" planes_mercator_sample100 "${ADSB_CHUNKS:-512}"          "$KEEP"
# The update loop reloads whatever the ledger does not account for, and a reload appends rather
# than replaces, so the ledger has to describe the import before the first update runs.
source "$DATASET_DIR/lib.sh"
adsb_seed_ledger
log "done: $(printf "%'d" "$(table_rows planes)") rows"
