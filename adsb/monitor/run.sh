#!/usr/bin/env bash
# runner: inline
# timeout: 2h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
# The import brings 159,063,506,242 rows; the update path adds to that, so this is a floor and
# not an equality.
assert_min_rows planes 159000000000
assert_min_rows planes_sample10 15800000000
assert_min_rows planes_sample100 1580000000
# airplanes.live must never appear: we are not allowed to offer bulk access to it. The enum still
# carries the value, so this is the check that it stays unused rather than a type guarantee.
assert_query "airplanes.live is excluded" "SELECT count() = 0 FROM \`$DB\`.planes WHERE data_source = 'airplanes.live'"
assert_query "airplanes.live is excluded from sample10" "SELECT count() = 0 FROM \`$DB\`.planes_sample10 WHERE data_source = 'airplanes.live'"
assert_query "airplanes.live is excluded from sample100" "SELECT count() = 0 FROM \`$DB\`.planes_sample100 WHERE data_source = 'airplanes.live'"
assert_query "all three feeds are present" "SELECT count() = 3 FROM (SELECT DISTINCT data_source FROM \`$DB\`.planes_sample100)"
# Sampling ratios, loosely: the samples are the upstream ones, drawn before our filter, so they
# are 10% and 1% of the same population and should stay close to that against the full table.
assert_query "sample10 is about a tenth of the table" "SELECT abs((SELECT count() FROM \`$DB\`.planes_sample10) / (SELECT count() FROM \`$DB\`.planes) - 0.1) < 0.01"
assert_query "sample100 is about a hundredth of the table" "SELECT abs((SELECT count() FROM \`$DB\`.planes_sample100) / (SELECT count() FROM \`$DB\`.planes) - 0.01) < 0.002"

# The ledger has to describe the table, in both directions.
#
# A date with rows but no ledger entry means the updater does not know it is there and would load
# it again - and a reload appends rather than replaces, so that is the duplication failure.
# ASKED OF THE 1% SAMPLE, because asking the full table costs four hours of scanning 159 billion
# rows and this runs every day; with the freshness checks below it came to eleven and three
# quarter hours, on a writer several other loaders are sharing. The samples are maintained by the
# same load_traces call that fills the table, so a date present in one is present in the other -
# and a date thin enough to miss a 1% sample is a hundred rows, which is not the duplication this
# is watching for. The row-count floors above still ask the full tables.
# MATCHED ON THE PAIR, not on the unit alone. Comparing only `unit` made this vacuous for
# adsbexchange: its units are first-of-month dates and adsb.lol has a daily unit for very nearly
# every date, so an adsbexchange month absent from the ledger still found a match and the check
# passed. adsbexchange 2024-07-01 was missing from the ledger on 2026-11-30 and this said nothing.
#
# A failure while an adsbexchange month is being loaded is expected rather than alarming: the rows
# go in batch by batch over several hours and the ledger row is written only when the month
# completes, so the table legitimately holds unledgered rows for that window. It clears itself.
# The state is also the genuinely risky one - a crash in that window leaves partial rows that the
# next run will load again - so the right fix is a third status recording a unit as in progress,
# which needs a new value in the adsb_loads enum and so a change to a published table.
assert_query "every day in the table is in the ledger" "
    SELECT count() = 0 FROM (
        SELECT DISTINCT data_source, if(data_source = 'adsbexchange', toStartOfMonth(date), date) AS unit
        FROM \`$DB\`.planes_sample100
        WHERE (data_source, unit) NOT IN (
            SELECT data_source, unit FROM \`$DB\`.adsb_loads FINAL WHERE status = 'loaded'))"
# And a day the ledger calls loaded with nothing behind it means an insert that wrote nothing.
assert_query "every loaded day in the ledger has rows" "
    SELECT count() = 0 FROM \`$DB\`.adsb_loads FINAL
    WHERE status = 'loaded' AND rows_loaded = 0 AND note = ''"

# Freshness, from the incremental path rather than the import.
# The 1% sample again, and the threshold divided by a hundred to match: two hours and five hours
# respectively against the full table, for an answer the sample gives in minutes.
assert_query "adsb.lol data is at most 4 days old" "SELECT max(date) >= today() - 4 FROM \`$DB\`.planes_sample100 WHERE data_source = 'adsb.lol'"
assert_query "recent days have > 100 k positions in the 1% sample" "SELECT min(c) > 100000 FROM (SELECT date, count() AS c FROM \`$DB\`.planes_sample100 WHERE data_source = 'adsb.lol' AND date >= today() - 10 AND date <= today() - 4 GROUP BY date)"
monitor_finish
