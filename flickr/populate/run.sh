#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 20G
# mode: once
# timeout: 48h
# Imports the geotagged Flickr photo metadata from the ClickHouse Cloud service.
#
# There is no from-upstream loader for this one: the original is a Hugging Face parquet dump (see
# the README for the chain from the Flickr API through bigdata-pw/Flickr to do-me/Flickr-Geo), and
# the Cloud copy is that already projected and sorted. Static - the crawl is not repeated.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/cloud-import.sh"
ensure_prereqs clickhouse
CLOUD_PREFIX=ADSB cloud_require
create_tables
mkdir -p "$WORK_DIR"
export CLOUD_PREFIX=ADSB
cloud_copy flickr_mercator flickr_photos 'mortonEncode(mercator_x, mercator_y)' flickr_mercator "${FLICKR_CHUNKS:-16}"
