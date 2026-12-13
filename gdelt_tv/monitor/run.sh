#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
T="\`$DB\`"
assert_min_rows gdelt_tv_days 1
assert_min_rows gdelt_tv_shows 1

# Against the source's own count. Measured 2026-11-28 by fetching every daily inventory from
# 2008 to that day: 5,605 days and 9,244,233 files, and nothing has been published since
# 2024-10-10. A load that stopped partway, or a source that refused us for a stretch of days,
# satisfies every check below that compares the tables with each other - only this one sees it.
assert_query "every day GDELT published is loaded (5,605 days, 2009-06-04 to 2024-10-10)" "
    SELECT count() >= 5605 AND min(day) = '2009-06-04' AND max(day) >= '2024-10-10'
    FROM $T.gdelt_tv_days FINAL"
# Days loaded with GDELT_TV_ACCEPT_MISSING: files the inventory lists that are 404 at the source,
# recorded short on purpose. 'day:missing'; anything short and not here is a failure.
#   20230619: CNNW_20230619_160000_Inside_Politics_With_Dana_Bash.5gram, RT_20230619_133000_Interview.5gram
GDELT_TV_ACCEPTED_SHORT="20230619:2"
accepted_short_sql="[$(tr ',' '\n' <<<"$GDELT_TV_ACCEPTED_SHORT" | sed -E "s/^([0-9]{4})([0-9]{2})([0-9]{2}):([0-9]+)$/(toDate('\1-\2-\3'), \4)/" | paste -sd,)]"
accepted_missing=$(( $(tr ',' '\n' <<<"$GDELT_TV_ACCEPTED_SHORT" | cut -d: -f2 | paste -sd+) ))
assert_query "every file GDELT listed is loaded (9,244,233, less $accepted_missing accepted 404s)" "
    SELECT sum(files_loaded) >= 9244233 - $accepted_missing FROM $T.gdelt_tv_days FINAL"
# And the inventories themselves, again, for the newest day and two others at random: a day that
# GDELT has since added files to is a day whose ledger row no longer matches the source.
for d in $(ch_query "SELECT formatDateTime(day, '%Y%m%d') FROM (SELECT day FROM $T.gdelt_tv_days FINAL ORDER BY day DESC LIMIT 1
                     UNION ALL SELECT day FROM (SELECT day FROM $T.gdelt_tv_days FINAL ORDER BY rand() LIMIT 2))"); do
    tmp="$(mktemp)"
    code="$(gdelt_tv_inventory "$d" "$tmp")"
    if [ "$code" = 200 ]; then
        assert_query "$d: the ledger lists as many files as GDELT's inventory does now ($(wc -l < "$tmp"))" "
            SELECT files_listed = $(wc -l < "$tmp") FROM $T.gdelt_tv_days FINAL WHERE day = toDate('$d')"
    else
        monitor_fail "$d is loaded but its inventory now answers $code"
    fi
    rm -f "$tmp"
done

assert_query "every loaded day has every file its inventory lists, bar the accepted 404s" "
    SELECT countIf(files_loaded != files_listed AND (day, toUInt32(files_listed - files_loaded)) NOT IN $accepted_short_sql) = 0
    FROM $T.gdelt_tv_days FINAL"
assert_query "a day is loaded once" "
    SELECT count() = uniqExact(day) FROM $T.gdelt_tv_days FINAL"
# No year inside the archive's span is thin. 2010 has the three days GDELT never published.
assert_query "every full year from 2010 to 2023 has at least 360 days" "
    SELECT min(c) >= 360 FROM (SELECT toYear(day) AS y, count() AS c FROM $T.gdelt_tv_days FINAL
                               WHERE y BETWEEN 2010 AND 2023 GROUP BY y)"

# Two independent counters. The ledger's rows come from the downloaded files, counted before the
# insert; the table's from the table. A day inserted twice, or inserted short, shows here - this
# is the check that caught the duplicated days of six other datasets.
assert_query "gdelt_tv_ngrams holds exactly the rows the ledger counted in the files" "
    SELECT (SELECT count() FROM $T.gdelt_tv_ngrams) = (SELECT sum(rows_loaded) FROM $T.gdelt_tv_days FINAL)"
assert_query "gdelt_tv_shows accounts for every n-gram row" "
    SELECT (SELECT sum(rows) FROM $T.gdelt_tv_shows) = (SELECT count() FROM $T.gdelt_tv_ngrams)"
assert_query "gdelt_tv_shows has a row for (nearly) every programme listed" "
    WITH (SELECT count() FROM $T.gdelt_tv_shows) AS s, (SELECT sum(shows) FROM $T.gdelt_tv_days FINAL) AS l
    SELECT s <= l AND s >= l * 0.995"
assert_unique gdelt_tv_shows identifier "a programme appears once"

# The shape of the data, checked on the programme table, which is small, rather than on twenty-eight
# billion rows.
assert_query "blocks are inside the archive's span" "
    SELECT min(first_block) >= '2009-06-04' AND max(last_block) < '2024-10-12' FROM $T.gdelt_tv_shows"
assert_query "blocks are ten-minute aligned" "
    SELECT countIf(toStartOfTenMinutes(first_block) != first_block OR toStartOfTenMinutes(last_block) != last_block) = 0
    FROM $T.gdelt_tv_shows"
assert_query "a programme's captions start no earlier than ten minutes before its scheduled start" "
    SELECT countIf(first_block < show_start - INTERVAL 10 MINUTE) / count() < 0.001 FROM $T.gdelt_tv_shows"
# Some are long - SFGTV board meetings and C-SPAN sessions run past 24 hours (1,638 minutes is
# the longest in October 2024) - but two days is a broken parse.
assert_query "a programme's captions span less than two days" "
    SELECT countIf(last_block - first_block >= 172800) = 0 FROM $T.gdelt_tv_shows"
assert_query "every programme has 1-grams" "
    SELECT countIf(words = 0) / count() < 0.001 FROM $T.gdelt_tv_shows"
# The East/West naming: the rows call every CNN recording CNN, whichever feed the archive kept.
assert_query "the West Coast feeds carry the channel's name" "
    SELECT countIf(archive_station = 'CNNW' AND station != 'CNN')
         + countIf(archive_station = 'FOXNEWSW' AND station != 'FOXNEWS')
         + countIf(archive_station = 'MSNBCW' AND station != 'MSNBC') = 0 FROM $T.gdelt_tv_shows"
assert_query "between 15 and 40 channels" "
    SELECT uniqExact(station) BETWEEN 15 AND 40 FROM $T.gdelt_tv_shows"
assert_query "n is one to five" "
    SELECT min(n) = 1 AND max(n) = 5 FROM $T.gdelt_tv_ngrams"
monitor_finish
