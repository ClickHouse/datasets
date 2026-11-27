#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 6 * * 2
# timeout: 6h
# Planetary Computer re-exports its GeoParquet weekly, between Monday 17:00 and Tuesday 03:00 UTC
# (every Last-Modified in the container on 2026-11-27 falls in that window), so Tuesday morning
# sees each week's files once. A week adds a newer file for the current month and, while the
# processors catch up, for a few months before it; the run loads those and removes the rows of the
# files they replace.
#
# A file is known by its name, which carries the time of its newest scene. Planetary Computer
# sometimes rewrites the whole export under the same names - all 439 files on 2026-11-23 - and a
# rewrite with an unchanged name is not reloaded: that would be 75 GB a time for no new scene.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
exec "$DATASET_DIR/populate/run.sh"
