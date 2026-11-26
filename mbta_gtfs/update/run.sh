#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 6 * * *
# timeout: 6h
# LAMP rewrites the current year's archive files around 02:00 UTC. The ledger leaves every file whose
# ETag has not changed alone, so a normal run is ~600 HEAD requests and the rebuild of the tables the
# night's new schedule touched.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
exec "$DATASET_DIR/populate/run.sh"
