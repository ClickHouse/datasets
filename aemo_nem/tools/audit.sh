#!/usr/bin/env bash
# Were rows lost to a key that is not unique? For every table, compares the rows of its newest month with what
# the files of that month held. Rows of the newest month are never replaced by a later one, so fewer of them
# means that two rows of one month had the same key. Prints: table, month, rows in files, rows in table.
# Two are expected: aemo_rooftop_pv_forecast, as AEMO repeated whole rows in its older files, and
# aemo_network_equipmentdetail, by seven blank rows valid from the year 2999 and again from 9999.
#   aemo_nem/tools/audit.sh [<month, like 2018-03-01>]
# With a month, registration tables appear too, because a later snapshot replaced their rows. The newest month alone
# is not enough: see key_check.py.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
load_config
ch_query "SELECT table, archive_month, sum(rows) AS n FROM \`$DB\`.aemo_files FINAL ${1:+WHERE archive_month = '$1'}
          GROUP BY table, archive_month ORDER BY table, archive_month DESC LIMIT 1 BY table FORMAT TSV" |
while IFS=$'\t' read -r t m n; do
    got="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` FINAL WHERE archive_month = '$m'")"
    [ "$got" = "$n" ] || printf '%s\t%s\t%s\t%s\n' "$t" "$m" "$n" "$got"
done
