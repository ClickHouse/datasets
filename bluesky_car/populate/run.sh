#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Mirrors a sample of the network's repositories. BLUESKY_CAR_REPOS sets how many; the run is
# resumable, so running it again with a larger number extends the mirror rather than starting over.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3
python3 -c 'import libipld' 2>/dev/null || python3 -m pip install --quiet --break-system-packages libipld
create_tables
bluesky_car_load bluesky_car_records bluesky_car_repos "${BLUESKY_CAR_REPOS:-25000}"
log "done: $(table_rows bluesky_car_records) records from $(table_rows bluesky_car_repos) repositories"
