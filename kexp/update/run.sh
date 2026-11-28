#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 25 11 * * *
# timeout: 6h
# Daily, at 03:25 in Seattle (11:25 UTC; 04:25 in summer). Nothing here depends on the hour.
#
# Plays change after they air: a DJ attaches the release, corrects a name, writes the note the next
# morning. So each day reloads, whole:
#
#   - the current UTC month and the one before it (about sixty requests), which covers every
#     correction made within a few weeks of air, and the month boundary on the 1st;
#   - the one month whose ledger row is oldest. Over the year that walks the whole archive, so an
#     edit or a deletion to a 2009 play arrives within about ten months rather than never. Thirty
#     requests a day.
#
# and rebuilds shows, hosts, programs and timeslots from scratch (about 72 requests; shows is 69 of
# them and takes some ten minutes).
#
# A month the ledger is missing - a backfill that has not finished - is the populate's work, not
# this script's; the monitor says so.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl jq python3
create_tables
kexp_check_columns

kexp_load_lists

cur="$(date -u +%Y-%m)"
prev="$(date -u -d "$cur-01 -1 month" +%Y-%m)"
oldest="$(ch_query "SELECT formatDateTime(month, '%Y-%m') FROM \`$DB\`.kexp_plays_months FINAL
                    WHERE month < toDate('$prev-01') ORDER BY loaded_at, month LIMIT 1")"
mapfile -t todo < <(printf '%s\n' "$cur" "$prev" ${oldest:+"$oldest"} | sort -u)
kexp_load_months "${todo[@]}"
