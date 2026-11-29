#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows usgs_minerals_series 130000
assert_query "at least 85 DS140 workbooks and the 6 DS896 ones are loaded (92 and 6 on 2026-11-29)" "
    SELECT uniqExactIf(file, series = 'ds140') >= 85 AND uniqExactIf(file, series = 'ds896') >= 6
    FROM \`$DB\`.usgs_minerals_files"
assert_query "every sheet in the ledger has values" "
    SELECT countIf(rows = 0) = 0 FROM \`$DB\`.usgs_minerals_files"

# The ledger is the parser's count; the table is what the server kept.
assert_query "the series table holds what the parser read, workbook by workbook" "
    SELECT count() = 0 FROM (
        SELECT file, sum(rows) AS l FROM \`$DB\`.usgs_minerals_files GROUP BY file) AS a
    FULL OUTER JOIN (SELECT file, count() AS t FROM \`$DB\`.usgs_minerals_series GROUP BY file) AS b USING (file)
    WHERE a.l != b.t"

# A misread layout shows up as numbers where symbols belong or years outside the record.
assert_query "years are between 1880 and next year" "
    SELECT min(year) >= 1880 AND max(year) <= toYear(today()) + 1 FROM \`$DB\`.usgs_minerals_series"
assert_query "DS140 copper reaches back to 1900" "
    SELECT min(year) = 1900 FROM \`$DB\`.usgs_minerals_series WHERE series = 'ds140' AND commodity = 'Copper'"
assert_query "most cells are numbers" "
    SELECT countIf(value IS NOT NULL) / count() > 0.7 FROM \`$DB\`.usgs_minerals_series"

# Known values, from the workbooks as published: US primary copper production in 1900 was
# 291,000 t; Chile's copper mine output passed five million tonnes in the 2000s (DS896).
assert_query "US copper primary production 1900 is 291,000 t" "
    SELECT any(value) = 291000 FROM \`$DB\`.usgs_minerals_series
    WHERE series = 'ds140' AND commodity = 'Copper' AND statistic = 'Primary production' AND year = 1900"
assert_query "Chile's copper mine total tops 5 Mt in some year" "
    SELECT max(value) > 5000000 FROM \`$DB\`.usgs_minerals_series
    WHERE series = 'ds896' AND commodity = 'Copper' AND country = 'Chile' AND statistic = 'Mine: Total'"

monitor_finish
