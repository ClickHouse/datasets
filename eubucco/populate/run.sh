#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Loads EUBUCCO - about 202 million European buildings with height, age and use - from the
# Source Cooperative mirror, one country at a time.
#
# Countries are attempted smallest first, so a run produces usable data within a minute rather
# than after Germany's 47 GB file. A country already in the table is skipped, so an interrupted
# run resumes at the country it reached.
#
#   EUBUCCO_ONLY=NLD,ESP eubucco/populate/run.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws
create_tables

countries="$(eubucco_countries)"
[ -n "$countries" ] || die "the mirror listed no country files"
log "$(wc -w <<<"$countries") countries in the mirror"

for c in $countries; do
    if [ -n "${EUBUCCO_ONLY:-}" ]; then
        # A `case`, not `printf | grep -qx`: under pipefail that pipeline reports 141 rather than 0
        # whenever grep matches early enough to SIGPIPE the printf, so the test inverts itself on
        # a long list. Harmless here while EUBUCCO_ONLY is short, wrong the day it is not.
        case ",${EUBUCCO_ONLY}," in *",$c,"*) ;; *) continue ;; esac
    fi
    [ "$(eubucco_rows "$c")" != 0 ] && continue
    eubucco_load_country "$c" || warn "$c: not loaded"
done
log "done: $(table_rows eubucco) buildings across $(ch_query "SELECT uniqExact(country) FROM \`$DB\`.eubucco") countries"
