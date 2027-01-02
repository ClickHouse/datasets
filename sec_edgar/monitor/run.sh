#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

################################################################################
# The filing index
################################################################################

# 27,466,231 on 2026-11-28; the index only grows.
assert_min_rows sec_edgar_filings 27000000
# The build replaces the table, so its ledger rows must sum to the table exactly; and they were
# counted from the files by a separate pass, so this is the source's own count.
assert_query "the newest index build's per-quarter rows sum to the table" "
    SELECT (SELECT sum(rows) FROM \`$DB\`.sec_edgar_index_files
            WHERE loaded_at = (SELECT max(loaded_at) FROM \`$DB\`.sec_edgar_index_files))
         = (SELECT count() FROM \`$DB\`.sec_edgar_filings)"
assert_query "per-quarter counts match the index files" "
    SELECT count() = 0 FROM (
        SELECT quarter, rows FROM \`$DB\`.sec_edgar_index_files
        WHERE loaded_at = (SELECT max(loaded_at) FROM \`$DB\`.sec_edgar_index_files)) AS l
    FULL JOIN (SELECT quarter, count() AS n FROM \`$DB\`.sec_edgar_filings GROUP BY quarter) AS t USING (quarter)
    WHERE l.rows != t.n"
assert_query "every quarter since 1993Q1 is in the index" "
    SELECT uniqExact(quarter) = (toYear(now()) - 1993) * 4 + toQuarter(now())
    FROM \`$DB\`.sec_edgar_filings"
assert_query "every filing is dated inside the quarter of its index file" "
    SELECT countIf(concat(toString(toYear(date_filed)), 'Q', toString(toQuarter(date_filed))) != quarter) = 0
    FROM \`$DB\`.sec_edgar_filings"
# EDGAR disseminates every business day; five days covers a long weekend.
assert_query "the index reaches the last few days" "
    SELECT max(date_filed) >= today() - 5 FROM \`$DB\`.sec_edgar_filings"
assert_query "accession numbers are well formed" "
    SELECT countIf(NOT match(accession_number, '^[0-9]{10}-[0-9]{2}-[0-9]{6}\$')) = 0 FROM \`$DB\`.sec_edgar_filings"
# Not (cik, accession, form) alone: 114 UPLOAD letters list one CIK under two names (a company
# renamed while the correspondence was open), and the index has a line for each.
assert_unique sec_edgar_filings "cik, accession_number, form, company"
assert_query "the big forms are all there" "
    SELECT countIf(form = '10-K') > 150000 AND countIf(form = '8-K') > 1500000
       AND countIf(form = '4') > 5000000 AND countIf(form = 'D') > 400000
    FROM \`$DB\`.sec_edgar_filings"

################################################################################
# The company register and filing details
################################################################################

# 994,712 filer files on 2026-11-28. The loader holds the build to the zip's own file count.
assert_min_rows sec_edgar_companies 950000
# CIK 0 is two placeholder filers of the SEC's own whose ten-digit ids do not fit UInt32.
assert_query "sec_edgar_companies: cik is unique" "
    SELECT max(c) = 1 FROM (SELECT count() AS c FROM \`$DB\`.sec_edgar_companies WHERE cik != 0 GROUP BY cik)"
assert_query "Apple is Apple Inc., formerly Apple Computer" "
    SELECT name = 'Apple Inc.' AND has(tickers, 'AAPL')
       AND arrayExists(x -> x.name = 'APPLE COMPUTER INC', former_names)
    FROM \`$DB\`.sec_edgar_companies WHERE cik = 320193"
assert_query "tickers and exchanges are parallel" "
    SELECT countIf(length(tickers) != length(exchanges)) = 0 FROM \`$DB\`.sec_edgar_companies"
assert_query "a few thousand filers have a ticker" "
    SELECT countIf(notEmpty(tickers)) BETWEEN 5000 AND 20000 FROM \`$DB\`.sec_edgar_companies"
# A filing the register lists should be in the index, and the other way round, give or take
# the night between the two being rebuilt. Joint filings are a row per CIK in both.
assert_min_rows sec_edgar_filing_details 27000000
# Almost unique: the SEC's own files list 4 filings twice under the same CIK (2026-11-28), in
# the recent list and an overflow file both. A rebuild that read a file twice would be thousands.
assert_query "a filing appears once per filer, give or take the SEC's own handful of repeats" "
    SELECT count() < 100 FROM (SELECT cik, accession_number FROM \`$DB\`.sec_edgar_filing_details
                               GROUP BY cik, accession_number HAVING count() > 1)"
assert_query "the filing details and the index list the same filings, give or take a day" "
    SELECT abs((SELECT uniqExact(cik, accession_number) FROM \`$DB\`.sec_edgar_filings)
             - (SELECT count() FROM \`$DB\`.sec_edgar_filing_details))
         < 0.001 * (SELECT count() FROM \`$DB\`.sec_edgar_filing_details)"
assert_query "the filing details reach the last few days" "
    SELECT max(acceptance_time) >= now() - INTERVAL 5 DAY FROM \`$DB\`.sec_edgar_filing_details"
assert_query "8-Ks carry item numbers" "
    SELECT countIf(notEmpty(items)) / count() > 0.9 FROM \`$DB\`.sec_edgar_filing_details
    WHERE form = '8-K' AND filing_date >= '2010-01-01'"

################################################################################
# The quarterly data sets
################################################################################

# Every table against its ledger, unit by unit. The ledger's loaded_rows is what query_log said
# the insert wrote; source_rows is the file's own line count, and the loader records a unit only
# when the two agree - so this is the source's count, held to per zip.
for fam in $SEC_FAMILIES; do
    while read -r t _; do
        assert_query "$t holds exactly what the ledger says, zip by zip" "
            SELECT count() = 0 FROM (
                SELECT unit, loaded_rows FROM \`$DB\`.sec_edgar_units WHERE table = '$t') AS l
            FULL JOIN (SELECT unit, count() AS n FROM \`$DB\`.\`$t\` GROUP BY unit) AS d USING (unit)
            WHERE l.loaded_rows != d.n"
    done < <(sec_family_tables "$fam")
    assert_query "$fam: every loaded zip has all $(sec_family_tables "$fam" | wc -l) of its tables" "
        SELECT countIf(c != $(sec_family_tables "$fam" | wc -l)) = 0
        FROM (SELECT unit, uniqExact(table) AS c FROM \`$DB\`.sec_edgar_units WHERE family = '$fam' GROUP BY unit)"
done
assert_query "every ledger row loaded what its file held" "
    SELECT countIf(loaded_rows != source_rows) = 0 FROM \`$DB\`.sec_edgar_units"
assert_query "a table of a zip is recorded once" "
    SELECT count() = uniqExact(family, unit, table) FROM \`$DB\`.sec_edgar_units"
# The listing pages had 83, 54 and 75 zips on 2026-11-28.
assert_query "the insider data sets run from 2006q1 without a gap" "
    WITH toUInt32(substring(unit, 1, 4)) * 4 + toUInt32(substring(unit, 6, 1)) AS ord
    SELECT min(unit) = '2006q1' AND max(ord) - min(ord) + 1 = count() AND count() >= 83
    FROM (SELECT DISTINCT unit FROM \`$DB\`.sec_edgar_units WHERE family = 'insider')"
assert_query "the Form D data sets run from 2008q1 without a gap" "
    WITH toUInt32(substring(unit, 1, 4)) * 4 + toUInt32(substring(unit, 6, 1)) AS ord
    SELECT min(unit) = '2008q1' AND max(ord) - min(ord) + 1 = count() AND count() >= 75
    FROM (SELECT DISTINCT unit FROM \`$DB\`.sec_edgar_units WHERE family = 'formd')"
assert_query "the 13F data sets are all there" "
    SELECT count() >= 54 FROM (SELECT DISTINCT unit FROM \`$DB\`.sec_edgar_units WHERE family = '13f')"
# The SEC publishes a quarter's data sets within about six weeks of its end.
assert_query "the newest insider filings are less than five months old" "
    SELECT max(filing_date) >= today() - 150 FROM \`$DB\`.sec_edgar_insider_submissions"
assert_query "the newest 13F filings are less than five months old" "
    SELECT max(filing_date) >= today() - 150 FROM \`$DB\`.sec_edgar_13f_submissions"
assert_query "the newest Form D filings are less than five months old" "
    SELECT max(filing_date) >= today() - 150 FROM \`$DB\`.sec_edgar_formd_submissions"

# The joined context columns. A transaction whose filing was not found in its own zip's
# submission table would carry issuer 0 and a 1970 date; the SEC's files have none.
for t in sec_edgar_insider_nonderiv_trans sec_edgar_insider_deriv_trans \
         sec_edgar_insider_nonderiv_holdings sec_edgar_insider_deriv_holdings; do
    assert_query "$t: every row found its filing" "
        SELECT countIf(issuer_cik = 0 OR filing_date = '1970-01-01') = 0 FROM \`$DB\`.\`$t\`"
done
assert_query "13F holdings: every row found its filing" "
    SELECT countIf(cik = 0 OR filing_date = '1970-01-01') = 0 FROM \`$DB\`.sec_edgar_13f_holdings"
for t in sec_edgar_insider_submissions sec_edgar_13f_submissions sec_edgar_formd_submissions; do
    assert_query "$t: every filing date parsed" "
        SELECT countIf(filing_date = '1970-01-01') = 0 FROM \`$DB\`.\`$t\`"
    assert_unique "$t" accession_number
done

# Columns read by position would fill the wrong fields if the SEC moved one without renaming it;
# these catch that.
assert_query "insider forms are 3, 4, 5 and their amendments" "
    SELECT countIf(document_type NOT IN ('3', '4', '5', '3/A', '4/A', '5/A')) = 0 FROM \`$DB\`.sec_edgar_insider_submissions"
assert_query "transactions are acquisitions or disposals" "
    SELECT countIf(trans_acquired_disposed NOT IN ('A', 'D')) = 0 FROM \`$DB\`.sec_edgar_insider_nonderiv_trans"
assert_query "ownership is direct or indirect" "
    SELECT countIf(direct_indirect_ownership NOT IN ('D', 'I')) = 0 FROM \`$DB\`.sec_edgar_insider_nonderiv_trans"
assert_query "open-market purchases and sales are both common" "
    SELECT countIf(trans_code = 'P') > 100000 AND countIf(trans_code = 'S') > 1000000 FROM \`$DB\`.sec_edgar_insider_nonderiv_trans"
assert_query "13F submissions are holdings reports, notices and their amendments" "
    SELECT countIf(submission_type NOT IN ('13F-HR', '13F-HR/A', '13F-NT', '13F-NT/A')) = 0 FROM \`$DB\`.sec_edgar_13f_submissions"
assert_query "13F positions are shares or principal" "
    SELECT countIf(shares_or_principal_type NOT IN ('SH', 'PRN')) / count() < 0.0001 FROM \`$DB\`.sec_edgar_13f_holdings"
assert_query "almost every CUSIP is nine characters" "
    SELECT countIf(length(cusip) = 9) / count() > 0.99 FROM \`$DB\`.sec_edgar_13f_holdings"
assert_query "value_usd is value in dollars on both sides of 2023-01-03" "
    SELECT countIf(filing_date < '2023-01-03' AND value_usd != value * 1000)
         + countIf(filing_date >= '2023-01-03' AND value_usd != value) = 0
    FROM \`$DB\`.sec_edgar_13f_holdings WHERE value IS NOT NULL"
# Apple's CUSIP, in the newest complete quarter: thousands of managers hold it, and their
# reported total is in the trillions of dollars once the units are right.
assert_query "Apple is held by thousands of managers, for hundreds of billions of dollars" "
    WITH (SELECT max(period_of_report) FROM \`$DB\`.sec_edgar_13f_submissions
          WHERE period_of_report <= today() - 120) AS q
    SELECT uniqExact(cik) > 3000 AND sum(value_usd) BETWEEN 3e11 AND 2e13
    FROM \`$DB\`.sec_edgar_13f_holdings
    WHERE cusip = '037833100' AND period_of_report = q AND submission_type = '13F-HR' AND put_call = ''"
assert_query "Form D submissions are notices and amendments" "
    SELECT countIf(submission_type NOT IN ('D', 'D/A')) = 0 FROM \`$DB\`.sec_edgar_formd_submissions"
assert_query "every Form D has one offering" "
    SELECT (SELECT count() FROM \`$DB\`.sec_edgar_formd_offerings) = (SELECT count() FROM \`$DB\`.sec_edgar_formd_submissions)"

monitor_finish
