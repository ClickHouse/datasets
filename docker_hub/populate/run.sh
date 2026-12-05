#!/usr/bin/env bash
# runner: inline
# mode: once
# There is no history to load: Docker Hub keeps no log of pushes, and the tables grow through the
# collector daemon (update/run.sh). This creates the tables and hands the collector its backfill
# seed: every namespace of docker_hub_2020 (about 1.27 million), the most pulled first. The
# collector reads the seed file once, into $STATE_DIR/collector/state.sqlite; namespaces it meets
# in the live feed are added as it goes.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables

seeds="$STATE_DIR/collector/seeds"
mkdir -p "$seeds"
if [ -e "$seeds/docker_hub_2020.txt" ] || [ -e "$seeds/docker_hub_2020.txt.imported" ]; then
    log "the docker_hub_2020 seed is already there"
elif ! table_exists docker_hub_2020_images; then
    warn "docker_hub_2020_images is not loaded; the backfill will only cover namespaces seen in the feed"
else
    # The official images first; the 500 names without a slash in docker_hub_2020 are display
    # names of official and store images (".NET Core"), not namespaces.
    { echo library
      ch_query "SELECT lower(splitByChar('/', image_name)[1]) AS ns FROM \`$DB\`.docker_hub_2020_images
                WHERE position(image_name, '/') > 0 AND ns != 'library' GROUP BY ns ORDER BY sum(pull_count) DESC, ns
                FORMAT TSVRaw"
    } >"$seeds/docker_hub_2020.txt.tmp"
    mv "$seeds/docker_hub_2020.txt.tmp" "$seeds/docker_hub_2020.txt"
    log "seeded $(wc -l <"$seeds/docker_hub_2020.txt") namespaces"
fi
log "start the collector with: lib/run.sh docker_hub update (cron runs it every minute once docker_hub is in DATASETS_CRON_DATASETS)"
