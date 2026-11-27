#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# disk: 200G
# Loads every image in the openfoodfacts-images bucket - about ten million photos, 6.6 TiB with
# their 400-pixel versions and OCR - one barcode prefix at a time, OFFIMG_JOBS at once. Resumable
# at the image: what is pending is worked out from the table on every run (see lib.sh).
#
#   populate/run.sh                  the whole job
#   populate/run.sh --unit <prefix>  one unit (what xargs runs)
#
# Needs openfoodfacts_products loaded first: the image metadata comes from it.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl

if [ "${1:-}" = --unit ]; then
    shift
    offimg_load_unit "$@"
    exit
fi
create_tables
table_exists openfoodfacts_products || die "openfoodfacts_products is not loaded; the image metadata comes from it"
offimg_run
