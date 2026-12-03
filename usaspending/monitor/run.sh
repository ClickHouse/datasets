#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The newest live generation of each kind, which is what the table must be.
live() {
    printf "(SELECT max(generation) FROM \`%s\`.usaspending_files FINAL WHERE kind = '%s' AND status = 'live')" "$DB" "$1"
}

for kind in contracts assistance; do
    t="usaspending_$kind"
    # About 110 and 135 million rows from the archive's FY2007 onwards (2026-11 generation), plus
    # FY2001-2006; the archive only grows.
    case "$kind" in contracts) min=100000000; key=contract_transaction_unique_key ;;
                    assistance) min=120000000; key=assistance_transaction_unique_key ;; esac
    assert_min_rows "$t" "$min"

    # The table is replaced whole from one generation, so it must hold exactly what the ledger says
    # that generation's files held - per fiscal year, not just in total.
    assert_query "$t holds exactly the rows the ledger records for its live generation" "
        SELECT (SELECT sum(rows) FROM \`$DB\`.usaspending_files FINAL
                WHERE kind = '$kind' AND status = 'live' AND generation = $(live "$kind"))
             = (SELECT count() FROM \`$DB\`.\`$t\`)"
    assert_query "$t: every fiscal year matches its ledger row" "
        SELECT count() = 0 FROM (
            SELECT fiscal_year, rows FROM \`$DB\`.usaspending_files FINAL
            WHERE kind = '$kind' AND status = 'live' AND generation = $(live "$kind")) AS l
        FULL JOIN (SELECT action_date_fiscal_year AS fiscal_year, count() AS n
                   FROM \`$DB\`.\`$t\` GROUP BY fiscal_year) AS c USING (fiscal_year)
        WHERE l.rows != c.n"
    # The year in progress is there from the first generation after it starts, usually November.
    assert_query "$t: every fiscal year from 2001 to the last closed one is loaded" "
        SELECT hasAll(groupArray(fiscal_year), range(2001, toYear(today()) + (toMonth(today()) >= 10)))
        FROM \`$DB\`.usaspending_files FINAL
        WHERE kind = '$kind' AND status = 'live' AND generation = $(live "$kind")"

    # Against the source's own count. USAspending's API counts transactions for a fiscal year and
    # award type; the archive is a few weeks older than the API, so a closed year may differ by its
    # late corrections and nothing more - except a year that closed less than 180 days before the
    # archive was generated, which agencies are still reporting into: it may be up to 15% short,
    # never over (FY2026 contracts were 7.3% short in the 2026-11-06 archive). The loader's rule.
    assert_query "$t: closed fiscal years agree with USAspending's own counts (0.5%; 15% short for a just-closed year)" "
        SELECT countIf(if(generation < makeDate(fiscal_year, 9, 30) + 180,
                          NOT (rows >= api_count * 0.85 AND rows <= api_count + greatest(1000, api_count * 0.005)),
                          abs(toInt64(rows) - toInt64(api_count)) > greatest(1000, api_count * 0.005))) = 0
        FROM \`$DB\`.usaspending_files FINAL
        WHERE kind = '$kind' AND status = 'live' AND generation = $(live "$kind")
          AND api_count IS NOT NULL AND fiscal_year < toYear(today()) + (toMonth(today()) >= 10)"

    # Monthly regeneration; seven weeks covers a late month without missing a dead updater.
    assert_query "$t: the live generation is less than 50 days old" "
        SELECT $(live "$kind") >= today() - 50"
    assert_query "$t: transactions in the last 60 days" "
        SELECT max(action_date) >= today() - 60 FROM \`$DB\`.\`$t\`"
    assert_query "$t: transaction keys of the last closed fiscal year are unique" "
        SELECT count() = uniqExact($key) FROM \`$DB\`.\`$t\`
        WHERE action_date_fiscal_year = toYear(today()) + (toMonth(today()) >= 10) - 1"
done

# Spot checks on the money and on the positional reading. FY2024 contracts are about 0.76 trillion
# dollars of obligations (USAspending's own figure); a shifted column would put a date or a code
# where the dollars are and fail the load, but a column of the wrong dollars would not.
assert_query "FY2024 contract obligations are between 0.5 and 1.2 trillion dollars" "
    SELECT sum(federal_action_obligation) BETWEEN 5e11 AND 1.2e12
    FROM \`$DB\`.usaspending_contracts WHERE action_date_fiscal_year = 2024"
assert_query "the Department of Defense awards the most contract dollars" "
    SELECT argMax(awarding_agency_code, s) = '097' FROM (
        SELECT awarding_agency_code, sum(federal_action_obligation) AS s
        FROM \`$DB\`.usaspending_contracts WHERE action_date_fiscal_year = 2024
        GROUP BY awarding_agency_code)"
assert_query "agency code 075 is Health and Human Services" "
    SELECT any(awarding_agency_name) = 'Department of Health and Human Services'
    FROM \`$DB\`.usaspending_assistance WHERE awarding_agency_code = '075'"
assert_query "FY2020 assistance includes the pandemic (over 2 trillion dollars)" "
    SELECT sum(federal_action_obligation) > 2e12
    FROM \`$DB\`.usaspending_assistance WHERE action_date_fiscal_year = 2020"
assert_query "recipient UEIs are twelve characters where present" "
    SELECT countIf(recipient_uei != '' AND length(recipient_uei) != 12) = 0
    FROM \`$DB\`.usaspending_contracts WHERE action_date_fiscal_year = 2024"

monitor_finish
