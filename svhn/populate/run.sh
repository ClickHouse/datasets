#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# Loads SVHN's cropped digits - 630,420 32x32 colour images in three splits, the pixels in the
# row - from the dataset's page at Stanford. The table is replaced whole.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
svhn_prereqs
create_tables
svhn_load
