#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 5,740,463 rows from the first 50 sample files on 2026-11-27; the whole crawl is billions.
assert_min_rows hospital_prices_charges 1000000000
assert_unique hospital_prices_files file_id

# The ledger has to agree with the table, file by file: a load that died between the insert and
# the ledger row, and was then loaded again, shows up as a file with twice its rows. Measured
# per file, so the check names which; summed, two errors of opposite sign would cancel.
assert_query "every file's ledger row count matches its rows in the table" "
    SELECT count() = 0 FROM (
        SELECT f.file_id, f.rows, c.n
        FROM (SELECT file_id, rows FROM \`$DB\`.hospital_prices_files FINAL) AS f
        LEFT JOIN (SELECT file_id, count() AS n FROM \`$DB\`.hospital_prices_charges GROUP BY file_id) AS c USING file_id
        WHERE f.rows != c.n)"
assert_query "no rows belong to a file the ledger does not know" "
    SELECT count() = 0 FROM \`$DB\`.hospital_prices_charges
    WHERE file_id NOT IN (SELECT file_id FROM \`$DB\`.hospital_prices_files)"

# The crawl. 4,540 websites served a cms-hpt.txt on 2026-11-27, listing 5,017 files; a crawl
# that found far fewer is a block or a network failure on our side, and the loader refuses to
# record one under 2,000, so this is the check that the latest recorded one is sane - and recent:
# the update runs monthly.
assert_query "the latest crawl found at least 3,000 cms-hpt.txt files" "
    SELECT countIf(entries > 0) >= 3000 FROM \`$DB\`.hospital_prices_domains
    WHERE run_date = (SELECT max(run_date) FROM \`$DB\`.hospital_prices_domains)"
assert_query "the latest crawl is less than 40 days old" "
    SELECT max(run_date) >= today() - 40 FROM \`$DB\`.hospital_prices_domains"

# Every file the latest crawl listed was fetched - successfully or not, but asked. A run that
# stopped half way leaves URLs with no fetch row, and every count above would still pass.
assert_query "every file listed by the latest crawl was fetched" "
    WITH (SELECT max(run_date) FROM \`$DB\`.hospital_prices_domains) AS d
    SELECT (SELECT uniqExact(url) FROM \`$DB\`.hospital_prices_fetches WHERE run_date = d)
         >= (SELECT uniqExact(u) FROM (
                 SELECT replaceAll(trimBoth(mrf_url), ' ', '%20') AS u FROM \`$DB\`.hospital_prices_locations
                 WHERE run_date = d) WHERE match(u, '^https?://[^\\\\s]+\$'))"
# The same expression as HP_URL_SQL in lib.sh: a URL the loader would queue. Exact, not 99%: the
# 1% slack once hid 20 files whose links had spaces in them.
# And most of them answered. 84% of HEAD requests got a 200 on 2026-11-27, 11% a 404 - links the
# hospitals never fixed - and the rest bot walls and timeouts. Under 70% is us, not them.
assert_query "at least 70% of the latest run's files were fetched" "
    SELECT countIf(http_status IN (200, 304)) / count() >= 0.7 FROM \`$DB\`.hospital_prices_fetches
    WHERE run_date = (SELECT max(run_date) FROM \`$DB\`.hospital_prices_fetches)"

# What could not be read. 2 of 51 sample files were not in a CMS layout (one an Excel workbook
# of contract tables, the other read fine as a workbook); a parser change that stops recognising
# a layout shows up here as a jump.
assert_query "fewer than 15% of files are unsupported or failed" "
    SELECT countIf(format IN ('unsupported', 'error')) / count() < 0.15 FROM \`$DB\`.hospital_prices_files FINAL"
assert_query "at least 3,000 files have rows" "
    SELECT countIf(rows > 0) >= 3000 FROM \`$DB\`.hospital_prices_files FINAL"

# Columns the parser fills from the header and the template. Each was complete in the samples;
# a drop means a layout the parser has stopped matching - the CSVWithNames trap, where a renamed
# column silently becomes defaults.
assert_query "rows have a state" "
    SELECT countIf(state = '') / count() < 0.05 FROM \`$DB\`.hospital_prices_charges"
assert_query "rows have a code" "
    SELECT countIf(code = '') / count() < 0.05 FROM \`$DB\`.hospital_prices_charges WHERE record_type = 'charge'"
assert_query "rows have a payer or a price" "
    SELECT countIf(payer_name = '' AND gross_charge IS NULL AND discounted_cash IS NULL) / count() < 0.05
    FROM \`$DB\`.hospital_prices_charges WHERE record_type = 'charge'"
assert_query "CPT codes look like CPT codes" "
    SELECT countIf(match(code, '^[0-9A-Z]{5}\$')) / count() > 0.95 FROM \`$DB\`.hospital_prices_charges
    WHERE code_type = 'CPT'"
assert_query "files have a hospital name and a template version" "
    SELECT countIf(hospital_name = '' OR version = '') / count() < 0.05 FROM \`$DB\`.hospital_prices_files FINAL
    WHERE rows > 0"

monitor_finish
