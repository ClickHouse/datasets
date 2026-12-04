#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# Loads COCO 2017 - 287,360 images with the JPEGs in the rows, and every annotation the 2017
# release has: instances with keypoints, captions, stuff and panoptic - from images.cocodataset.org.
#
#   COCO_SPLITS='val train test unlabeled'   which image splits to load
#   COCO_DOWNLOAD_DIR=...                     where the 49.5 GB of zips go (default: the work dir)
#   COCO_FORCE=1                              rebuild what is already loaded
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse wget unzip python3
create_tables

coco_download
coco_flatten_all
coco_load_annotations
for s in $COCO_SPLITS; do
    coco_load_split "$s"
done
log "done: $(table_rows coco_images) images, $(table_rows coco_annotations) objects, $(table_rows coco_captions) captions"
