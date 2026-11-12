#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 120h
# The images: 3,921 tarballs, about 32 terabytes, two days or more of transfer.
#
# A separate action from populate and update, with its own lock, because it writes a different
# table from a different source and must neither wait for the text reload nor hold it up.
#
# Resumable at the tarball. fourplebs_image_files records each one as it lands, and a rerun
# skips what is already there - which it will need to, because a transfer this long does not
# finish in one attempt.
#
# There is no cron for this. Each dated snapshot on the Internet Archive is the whole archive
# again, so "updating" would mean downloading another thirty-two terabytes; when 4plebs
# publishes a complete newer dump, that is a decision to make rather than a job to schedule.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 aria2
plebs_images_run
