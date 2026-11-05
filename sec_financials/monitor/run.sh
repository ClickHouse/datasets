#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows sec_financials 150000000
assert_min_rows sec_financials_submissions 400000
assert_min_rows sec_financials_presentation 30000000
assert_min_rows sec_financials_tags 100000
assert_min_rows sec_financials_quarters 50

# Two counters per table per quarter: the line count of the source file and what query_log says
# arrived. The loader refuses to record a quarter unless all four agree, so these should be exact
# everywhere, and a disagreement means a quarter was recorded by something other than the loader.
assert_query "the facts table holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.sec_financials)
         = (SELECT sum(num_loaded) FROM \`$DB\`.sec_financials_quarters FINAL)"
assert_query "the submissions table holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.sec_financials_submissions)
         = (SELECT sum(sub_loaded) FROM \`$DB\`.sec_financials_quarters FINAL)"
assert_query "the presentation table holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.sec_financials_presentation)
         = (SELECT sum(pre_loaded) FROM \`$DB\`.sec_financials_quarters FINAL)"
assert_query "every quarter loaded exactly what its files contained" "
    SELECT countIf(sub_loaded != sub_rows OR num_loaded != num_rows
                OR pre_loaded != pre_rows OR tag_loaded != tag_rows) = 0
    FROM \`$DB\`.sec_financials_quarters FINAL"
assert_query "a quarter is loaded once" "
    SELECT count() = uniqExact(quarter) FROM \`$DB\`.sec_financials_quarters FINAL"
# Tags are the exception and deliberately so: the table is a ReplacingMergeTree keyed on
# (tag, version), so us-gaap/2023 arriving in every quarter of 2023 and 2024 collapses to one row
# instead of accumulating sixty copies. It must therefore be SMALLER than the sum of its loads.
assert_query "the tag table is deduplicated, not accumulated" "
    SELECT (SELECT count() FROM \`$DB\`.sec_financials_tags FINAL)
         < (SELECT sum(tag_loaded) FROM \`$DB\`.sec_financials_quarters FINAL)"

# The quarters are contiguous. A hole means a quarter failed and nobody noticed, and since each
# quarter is a disjoint set of filings, nothing else in the data would look wrong. 'YYYYqN' maps
# to the ordinal year*4 + N, so contiguity is just "as many quarters as the span covers".
assert_query "the quarters are contiguous from the first to the last" "
    WITH toUInt32(substring(quarter, 1, 4)) * 4 + toUInt32(substring(quarter, 6, 1)) AS ord
    SELECT max(ord) - min(ord) + 1 = count() FROM \`$DB\`.sec_financials_quarters FINAL"
assert_query "the archive starts in 2009 and reaches the last year" "
    SELECT min(quarter) < '2010' AND max(quarter) >= concat(toString(toYear(now()) - 1), 'q1')
    FROM \`$DB\`.sec_financials_quarters FINAL"

# Referential integrity. A fact whose filing is not in the submissions table cannot be attributed
# to a company, which makes it useless; the loader undoes a quarter rather than let that happen,
# so this is checking that the undo works.
# Almost every fact, not every fact. Four filings from 2013 appear in num.txt and pre.txt with
# no row in their quarter's sub.txt - 1,953 facts out of 188 million, verified present in the
# SEC's own files and absent from the SEC's own submission list. That is upstream, and the
# tolerance is tight enough that a loader which actually lost a quarter's submissions (seven
# thousand filings, millions of facts) would still fail this.
assert_query "all but a handful of facts belong to a known filing" "
    SELECT count() / (SELECT count() FROM \`$DB\`.sec_financials) < 0.0001
    FROM \`$DB\`.sec_financials
    WHERE adsh NOT IN (SELECT adsh FROM \`$DB\`.sec_financials_submissions)"
assert_query "every presentation row belongs to a known filing" "
    SELECT count() = 0 FROM \`$DB\`.sec_financials_presentation
    WHERE adsh NOT IN (SELECT adsh FROM \`$DB\`.sec_financials_submissions)"
assert_query "a filing appears once" "
    SELECT count() = uniqExact(adsh) FROM \`$DB\`.sec_financials_submissions"

# The consolidated/breakdown distinction, which is the one thing a reader of this table has to
# understand. More than half the rows carry a `segments` qualifier and are components of a
# figure that is also present; summing a tag without excluding them roughly doubles it. If a
# future release stopped populating segments, every query written against this dataset would
# start silently returning different numbers, so both kinds must be present.
assert_query "both consolidated and segmented facts are present" "
    SELECT countIf(segments = '') > 0 AND countIf(segments != '') > 0 FROM \`$DB\`.sec_financials"
assert_query "between 20% and 70% of recent facts carry a segment" "
    SELECT countIf(segments != '') / count() BETWEEN 0.2 AND 0.7
    FROM \`$DB\`.sec_financials WHERE ddate >= toDate('2023-01-01')"

# qtrs is a duration in quarters: 0 an instant, 4 a year. It is not bounded at 8 - 0.3% of facts
# run longer, because development-stage filers report inception-to-date figures - so the check is
# that the long tail stays a tail, and that nothing exceeds the width of the column. The width is
# what matters: a value above it would wrap to something small, turning a sixty-year cumulative
# into an instant. The loader throws rather than let that happen; this is the second line.
#
# The column is UInt16 because the SEC derives qtrs from the period the filer declared, so a
# typo'd year comes back as a duration: 740 quarters for 0001511164-18-000281, and 7,288 - 1,822
# years - for the worst of them. It used to be UInt8, and this check used to read 255.
assert_query "qtrs fits the column and the long durations stay rare" "
    SELECT max(qtrs) <= 65535 AND countIf(qtrs > 8) / count() < 0.01 FROM \`$DB\`.sec_financials"
assert_query "both instants and durations are present" "
    SELECT countIf(qtrs = 0) > 0 AND countIf(qtrs = 4) > 0 FROM \`$DB\`.sec_financials"
# Missing values are normal - a filer can tag a fact without a number - but all or none would
# mean the column stopped parsing or that blanks were being read as zero.
assert_query "between 0.1% and 20% of facts have no value" "
    SELECT countIf(value IS NULL) / count() BETWEEN 0.001 AND 0.2 FROM \`$DB\`.sec_financials"
assert_query "every value that exists is finite" "
    SELECT countIf(isNaN(value) OR NOT isFinite(value)) = 0
    FROM \`$DB\`.sec_financials WHERE value IS NOT NULL"

# Dates. XBRL filing began in 2009 and a ddate far in the future is a filer typo that would
# otherwise stretch every time axis drawn from this table; a few are tolerated, a flood is not.
assert_query "filing dates are between 2009 and today" "
    SELECT min(filed) >= toDate('2009-01-01') AND max(filed) <= today() + 1
    FROM \`$DB\`.sec_financials_submissions WHERE filed > toDate('1970-01-01')"
assert_query "almost every period end is within living memory" "
    SELECT countIf(ddate < toDate('1990-01-01') OR ddate > today() + 365) / count() < 0.001
    FROM \`$DB\`.sec_financials"

# Anchors on numbers that can be checked against the world. Apple's CIK is 320193 and its
# consolidated total assets have been between 300 and 400 billion dollars for years - a wide
# band that catches a units error or a segments leak, not a restatement.
assert_query "Apple's total assets are in the hundreds of billions" "
    SELECT max(n.value) BETWEEN 2e11 AND 6e11
    FROM \`$DB\`.sec_financials AS n
    INNER JOIN \`$DB\`.sec_financials_submissions AS s USING (adsh)
    WHERE s.cik = 320193 AND n.tag = 'Assets' AND n.qtrs = 0
      AND n.segments = '' AND n.coreg = '' AND n.uom = 'USD'
      AND n.ddate >= toDate('2020-01-01')"
assert_query "the big standard tags are all present" "
    SELECT countIf(tag IN ('Assets', 'Liabilities', 'NetIncomeLoss', 'StockholdersEquity',
                           'CashAndCashEquivalentsAtCarryingValue')) = 5
    FROM (SELECT DISTINCT tag FROM \`$DB\`.sec_financials
          WHERE tag IN ('Assets', 'Liabilities', 'NetIncomeLoss', 'StockholdersEquity',
                        'CashAndCashEquivalentsAtCarryingValue'))"
assert_query "10-K and 10-Q are the bulk of the filings" "
    SELECT countIf(form IN ('10-K', '10-Q')) / count() > 0.7
    FROM \`$DB\`.sec_financials_submissions"
# Custom tags are the majority of the vocabulary and a small minority of the facts. If custom
# were ever read as always-false the distinction between comparable and private tags would
# vanish silently.
assert_query "the tag table has both standard and custom elements" "
    SELECT countIf(custom) > 0 AND countIf(NOT custom) > 0
    FROM \`$DB\`.sec_financials_tags FINAL"

# Nothing sits on a type boundary. toDateOrNull saturates rather than refusing, so a filer's
# typo'd year used to land on 2149-06-06 - the Date maximum - and read as a real period end.
# The columns are Date32 now and hold what was written; if either boundary reappears, the
# parse has been narrowed back to Date somewhere.
assert_query "no fact date sits on the old Date maximum" "
    SELECT countIf(ddate = toDate32('2149-06-06')) = 0 FROM \`$DB\`.sec_financials"
assert_query "out-of-range filer dates survive as themselves" "
    SELECT countIf(ddate > toDate32('2100-01-01')) > 0 FROM \`$DB\`.sec_financials"

monitor_finish
