#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows bls_observations 450000000
assert_min_rows bls_series 150000000
assert_min_rows bls_codes 150000
assert_min_rows bls_aspects 18000000
assert_min_rows bls_surveys 60
assert_min_rows bls_files 1500

# The deduplication, which is the one thing in this loader that could go wrong silently. The
# source publishes recent years twice - once in each survey's .data.0.Current file and once in
# its subject files - and the staging table is a ReplacingMergeTree so that the compaction before
# the swap removes the second copy. If a staging table ever swapped without being compacted into
# one part, the duplicates would survive and every average in the dataset would be weighted
# towards the last twenty years.
# Grouping by 481 million distinct keys is a hash table far larger than the 8 GB a health check
# is allowed, and `optimize_aggregation_in_order` alone does not fix it - the table has several
# parts and the aggregation still merges across them. Spilling to disk does: the check reads the
# whole table in forty seconds and uses three gigabytes. The sort key is the GROUP BY key, so
# there is nothing cleverer to do here than to let it sort.
assert_query "no observation is here twice" "
    SELECT count() = 0 FROM (
        SELECT survey, series_id, year, period FROM \`$DB\`.bls_observations
        GROUP BY survey, series_id, year, period HAVING count() > 1
        SETTINGS optimize_aggregation_in_order = 1,
                 max_bytes_before_external_group_by = 3000000000, max_threads = 8)"
# And the duplicates that were removed really were duplicates. The ledger counts lines read; the
# table counts rows kept; the difference is the overlap and nothing else, so it has to be
# positive and smaller than the table.
assert_query "the ledger read more lines than the table kept, and not absurdly more" "
    WITH (SELECT sum(rows) FROM \`$DB\`.bls_files FINAL WHERE kind = 'data') AS read_,
         (SELECT count() FROM \`$DB\`.bls_observations) AS kept
    SELECT read_ >= kept AND read_ < kept * 2"

# Periods and dates. `date` being NULL for exactly the three aggregate periods is what every
# example query here relies on, and a new period code in a future release would break it
# quietly - the row would get a NULL date and disappear from anything that filters on one.
assert_query "the period codes are the ones BLS defines" "
    SELECT count() = 0 FROM \`$DB\`.bls_observations
    WHERE period NOT IN ('A01','M01','M02','M03','M04','M05','M06','M07','M08','M09','M10','M11',
                         'M12','M13','Q01','Q02','Q03','Q04','Q05','S01','S02','S03')"
assert_query "date is null for exactly the aggregate periods" "
    SELECT countIf(date IS NULL AND period NOT IN ('M13','Q05','S03')) = 0
       AND countIf(date IS NOT NULL AND period IN ('M13','Q05','S03')) = 0
    FROM \`$DB\`.bls_observations"
assert_query "the month in date is the month in period" "
    SELECT count() = 0 FROM \`$DB\`.bls_observations
    WHERE period LIKE 'M%' AND date IS NOT NULL
      AND (toYear(date) != year OR toMonth(date) != toUInt8(substring(period, 2, 2)))"
# A series that carries both A01 and a sub-annual period makes `date IS NOT NULL` return the
# months and the year, which double-counts. Sixteen series in the household survey do it, all
# ending ...49790 or ...49864, with seven stray annual rows between 2006 and 2012 against
# monthly data from 2000 to now. It is an oddity of the source rather than of this loader, it is
# 112 rows, and it is in bls_observations.sql - but if it ever spreads, the rule that makes
# `date` safe to filter on has stopped being safe and this should say so.
assert_query "only the sixteen known household series mix A01 with finer periods" "
    SELECT count() = 16 AND uniqExact(survey) = 1 AND any(survey) = 'ln' FROM (
        SELECT survey, series_id FROM \`$DB\`.bls_observations
        GROUP BY survey, series_id
        HAVING countIf(period = 'A01') > 0
           AND countIf(period IN ('M01','M02','M03','M04','M05','M06','M07','M08','M09','M10',
                                  'M11','M12','Q01','Q02','Q03','Q04','S01','S02')) > 0
        SETTINGS optimize_aggregation_in_order = 1,
                 max_bytes_before_external_group_by = 3000000000, max_threads = 8)"

# Missing values. '-' in the source has to arrive as NULL; the failure mode is a loader that
# turns it into 0.0, which would put a zero injury count on the cells BLS suppressed.
assert_query "missing values are null" "
    SELECT countIf(value IS NULL) > 1000000 FROM \`$DB\`.bls_observations"
assert_query "the suppressed surveys really are suppressed" "
    SELECT countIf(value IS NULL) / count() > 0.05 FROM \`$DB\`.bls_observations WHERE survey = 'or'"

# The series side. Every observation should describe a series the survey also documents - except
# where the survey ships no series file at all, which is where this would otherwise fail.
# A spot check on four surveys rather than all sixty-six: the join side is bls_series, and
# putting all 184 million of it in a hash table is more memory than a health check may have.
# These four are the ones anybody reads, between them cover prices, payrolls, vacancies and
# local unemployment, and would all break together if the series files stopped being parsed.
assert_query "every observation belongs to a described series" "
    SELECT count() = 0 FROM (
        SELECT o.series_id FROM \`$DB\`.bls_observations AS o
        LEFT ANTI JOIN (SELECT series_id FROM \`$DB\`.bls_series
                        WHERE survey IN ('cu', 'ce', 'jt', 'la')) AS s USING (series_id)
        WHERE o.survey IN ('cu', 'ce', 'jt', 'la') LIMIT 1)"
assert_query "half the surveys publish no title, and label covers them" "
    SELECT countIf(title = '') > 100000000 AND countIf(label = '') / count() < 0.02
    FROM \`$DB\`.bls_series"
assert_query "attrs decoded into something" "
    SELECT countIf(length(attrs) = 0) / count() < 0.01 FROM \`$DB\`.bls_series"

# The code tables, and the one place the loader knowingly gives up. The two collective bargaining
# surveys publish six mapping files each as 1990s fixed-width text with a title line, a rule of
# dashes and descriptions wrapped onto unkeyed continuation lines; those twelve are not read.
# Everything else that is fixed-width has a header and is. If the list ever grows past twelve,
# something changed at the source and the gap is no longer the documented one.
assert_query "the twelve unread mapping files are the collective bargaining ones" "
    SELECT count() = 12 FROM \`$DB\`.bls_files FINAL
    WHERE kind = 'fixed-width' AND survey IN ('bg', 'bp')"
assert_query "no other survey has an unread mapping file" "
    SELECT count() = 0 FROM \`$DB\`.bls_files FINAL
    WHERE kind = 'fixed-width' AND survey NOT IN ('bg', 'bp')"
assert_query "every survey with observations has code tables, bg and bp aside" "
    WITH (SELECT groupUniqArray(survey) FROM \`$DB\`.bls_codes) AS have
    SELECT count() = 0 FROM \`$DB\`.bls_surveys FINAL
    WHERE observations > 0 AND NOT has(have, survey) AND survey NOT IN ('bg', 'bp')"

# The numbers themselves, against values that are published and quotable. The CPI for all urban
# consumers started at 9.8 in January 1913 and the index is 1982-84 = 100, so the current value
# is above 300 and the 1913 one is below 11. A column read from the wrong position, a decimal
# point lost in the trim, a '-' read as zero: all of them break one of these.
assert_query "the CPI starts in January 1913 at 9.8" "
    SELECT round(value, 1) = 9.8 FROM \`$DB\`.bls_observations
    WHERE series_id = 'CUUR0000SA0' AND year = 1913 AND period = 'M01'"
assert_query "the CPI is above 300 now" "
    SELECT argMax(value, date) > 300 FROM \`$DB\`.bls_observations
    WHERE series_id = 'CUUR0000SA0' AND date IS NOT NULL"
assert_query "the unemployment rate is a percentage" "
    SELECT min(value) > 1 AND max(value) < 30 FROM \`$DB\`.bls_observations
    WHERE series_id = 'LNS14000000' AND date IS NOT NULL"
assert_query "payroll employment is in thousands and is above 150 million" "
    SELECT argMax(value, date) BETWEEN 150000 AND 200000 FROM \`$DB\`.bls_observations
    WHERE series_id = 'CES0000000001' AND date IS NOT NULL"

# Freshness. BLS publishes something most weekdays; a cache that has stopped being refreshed
# shows up here before it shows up in anyone's query.
assert_query "the source files were touched within the last month" "
    SELECT max(modified) > now() - INTERVAL 31 DAY FROM \`$DB\`.bls_files FINAL"
assert_fresh bls_surveys loaded_at '3 DAY'
assert_query "the survey counts agree with the tables" "
    SELECT countIf(s.observations != o.n) = 0 FROM \`$DB\`.bls_surveys AS s FINAL
    INNER JOIN (SELECT survey, count() AS n FROM \`$DB\`.bls_observations GROUP BY survey) AS o
        ON o.survey = s.survey"

# The aspect files, which sit among the mapping files and are not mapping files: they are keyed
# by series, year and period and hold standard errors. Reading them as codes - which is what the
# file name invites - put twenty million rows of nonsense in bls_codes the first time.
assert_query "the aspects are keyed like observations, not like codes" "
    SELECT count() = 0 FROM \`$DB\`.bls_aspects WHERE year < 1900 OR period = ''"
assert_query "no aspect file ended up in bls_codes" "
    SELECT count() = 0 FROM \`$DB\`.bls_codes WHERE dimension = 'aspect'"
assert_query "the time use survey publishes a standard error for its estimates" "
    SELECT count() > 100000 FROM \`$DB\`.bls_aspects WHERE survey = 'tu' AND aspect = 'E'"

monitor_finish
