#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

LDA_BASE="${LDA_BASE:-https://lda.gov/api/v1}"
LDA_UA="${LDA_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

# 2,004,765 filings and 676,985 contribution reports on 2026-11-28.
assert_query "at least 2.0 million filings" "
    SELECT uniqExact(filing_uuid) >= 2000000 FROM \`$DB\`.senate_lda_filings"
assert_query "at least 0.67 million contribution reports" "
    SELECT uniqExact(filing_uuid) >= 670000 FROM \`$DB\`.senate_lda_contributions"

# Every month from 1999-01 to the current one, plus early and future, for both endpoints.
assert_query "every month since 1999 is in the ledger for both endpoints" "
    SELECT countIf(n != dateDiff('month', toDate('1999-01-01'), toStartOfMonth(today())) + 3) = 0
    FROM (SELECT endpoint, uniqExact(unit) AS n FROM \`$DB\`.senate_lda_units GROUP BY endpoint)
    WHERE endpoint IN ('filings', 'contributions')"

# The ledger against the tables: the newest load of each month says how many filings the API had
# for it, and the tables must hold exactly that many distinct filings. A month loaded twice is
# not a double count here - the tables are ReplacingMergeTree and this counts distinct ids.
for pair in filings:senate_lda_filings contributions:senate_lda_contributions; do
    ep="${pair%%:*}"; t="${pair#*:}"
    assert_query "$t holds exactly the filings the ledger counted" "
        SELECT (SELECT sum(c) FROM (SELECT argMax(api_count, loaded_at) AS c FROM \`$DB\`.senate_lda_units
                                    WHERE endpoint = '$ep' GROUP BY unit))
             = (SELECT uniqExact(filing_uuid) FROM \`$DB\`.\`$t\`)"
done

# And against the source itself, now: one request for the API's total. The table may trail by the
# day since the last update, which at a quarterly deadline is a few thousand filings.
api_total="$(curl -fsS --max-time 120 -A "$LDA_UA" ${LDA_API_KEY:+-H "Authorization: Token $LDA_API_KEY"} \
             "$LDA_BASE/filings/?page_size=1" \
             | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["count"])' 2>/dev/null || true)"
if [ -n "$api_total" ]; then
    assert_query "the filings table is within 0.5% of the API's $api_total" "
        SELECT abs(toInt64(uniqExact(filing_uuid)) - $api_total) <= $api_total * 0.005
        FROM \`$DB\`.senate_lda_filings"
else
    monitor_fail "could not ask the LDA API for its filing count"
fi

# Nested records against their parents' counts, both deduplicated.
assert_query "activities match the filings' activity counts" "
    SELECT (SELECT sum(activity_count) FROM \`$DB\`.senate_lda_filings FINAL)
         = (SELECT count() FROM \`$DB\`.senate_lda_activities FINAL)"
assert_query "foreign entities match the filings' counts" "
    SELECT (SELECT sum(foreign_entity_count) FROM \`$DB\`.senate_lda_filings FINAL)
         = (SELECT count() FROM \`$DB\`.senate_lda_foreign_entities FINAL)"
assert_query "contribution items match the reports' item counts" "
    SELECT (SELECT sum(item_count) FROM \`$DB\`.senate_lda_contributions FINAL)
         = (SELECT count() FROM \`$DB\`.senate_lda_contribution_items FINAL)"

# Freshness: filings are posted every working day.
assert_query "a filing posted in the last 7 days" "
    SELECT max(dt_posted) >= now() - INTERVAL 7 DAY FROM \`$DB\`.senate_lda_filings"
assert_query "the update has loaded the current month today or yesterday" "
    SELECT max(loaded_at) >= now() - INTERVAL 2 DAY FROM \`$DB\`.senate_lda_units
    WHERE unit = formatDateTime(today(), '%Y-%m')"

# Fixed points: every quarterly report names a registrant and a client, filing years are the
# act's, and quarters since 2008 carry the issue codes a report must list.
assert_query "filings name a registrant and a client" "
    SELECT countIf(registrant_id = 0 OR registrant_name = '') = 0
       AND countIf(client_id = 0 AND filing_type LIKE 'Q%') = 0
    FROM \`$DB\`.senate_lda_filings"
assert_query "filing years run from 1999 to next year" "
    SELECT min(filing_year) >= 1999 AND max(filing_year) <= toYear(today()) + 1 FROM \`$DB\`.senate_lda_filings"
assert_query "quarterly reports since 2008 almost all list an issue code" "
    SELECT countIf(activity_count = 0) / count() < 0.2
    FROM \`$DB\`.senate_lda_filings WHERE filing_type IN ('Q1', 'Q2', 'Q3', 'Q4') AND filing_year >= 2008"
assert_query "contribution types are the five the LD-203 has" "
    SELECT countIf(contribution_type NOT IN ('feca', 'he', 'me', 'ple', 'pic')) = 0
    FROM \`$DB\`.senate_lda_contribution_items"

monitor_finish
