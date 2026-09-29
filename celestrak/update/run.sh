#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 10 */6 * * *
# timeout: 1h
# Every six hours, not every two. CelesTrak recomputes GP data every two hours and asks that nobody
# fetch faster than that; six is inside the policy with room to spare, and a satellite's elements do
# not move enough in four hours to be worth the load on a service that is already straining. The
# SATCAT is fetched on the same pass, well inside its "once or twice a day".
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
celestrak_load_satcat celestrak_satcat
celestrak_load_gp celestrak_gp
log "done: $(table_rows celestrak_gp) element sets held"
