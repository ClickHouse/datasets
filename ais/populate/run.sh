#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 50G
# mode: once
# timeout: 240h
# Imports the AIS tables from the ClickHouse Cloud service that also holds the planes data, so the
# credentials are the same ADSB_CH_* ones - one service, two datasets.
#
# The source merges two feeds under one schema: AISHub's global terrestrial feed from 2024-03, and
# NOAA MarineCadastre's US coastal archive for 2024. `data_source` keeps them apart there, but not
# here: see lib.sh. Everything here may be redistributed, so unlike adsb nothing is filtered out.
#
# Earlier versions of this dataset fetched MarineCadastre's yearly CSVs directly and never ran;
# the Cloud copy is both wider (global, not US) and already parsed, so the loader now copies it.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/cloud-import.sh"
ensure_prereqs clickhouse
export CLOUD_PREFIX=ADSB
# Both source tables carry `timestamp`, and both are fed by the same upstream pipeline as adsb.
# The copy is 22 billion rows and takes many hours, so pin the completeness check to a
# watermark: without one a batch landing mid-copy makes the exact-total comparison
# unsatisfiable for ever, which is precisely how the adsb load wedged itself. The source
# looked static over a short sample, which proves nothing - see cloud_copy for the reasoning.
export CLOUD_WATERMARK="${CLOUD_WATERMARK:-timestamp}"
cloud_require
create_tables
mkdir -p "$WORK_DIR"

cloud_copy ais_vessel_names ais_vessel_names 'mmsi' ais_vessel_names "${AIS_CHUNKS_NAMES:-16}"
cloud_copy ais_mercator ais_positions 'mortonEncode(mercator_x, mercator_y)' ais_mercator_sample100 "${AIS_CHUNKS:-64}"
log "done: $(printf "%'d" "$(table_rows ais_positions)") rows"
