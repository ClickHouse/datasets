#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows baci 250000000
assert_min_rows baci_years 25
assert_min_rows baci_countries 200
assert_min_rows baci_products 5000

# Two independent counters. The source states how many rows each yearly CSV holds and query_log
# states how many arrived; the ledger keeps both. A loader that exits zero having written nothing,
# or having written most of a year, is the failure this dataset is arranged to catch - no query
# over world trade would ever look wrong because four million flows were missing.
assert_query "the table holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.baci)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.baci_years FINAL)"
assert_query "every year loaded exactly what its file contained" "
    SELECT countIf(rows_loaded != source_rows) = 0 FROM \`$DB\`.baci_years FINAL"
assert_query "a year is loaded once" "
    SELECT count() = uniqExact((hs, year)) FROM \`$DB\`.baci_years FINAL"

# One release only. CEPII re-estimates the whole reconciliation each January, so two releases in
# one table means 2010 is partly V202501 and partly V202401 - wrong in a way no row count sees.
assert_query "every year comes from the same CEPII release" "
    SELECT uniqExact(version) = 1 FROM \`$DB\`.baci_years FINAL"
# And one nomenclature. The same trade exists seven times over in CEPII's publication; if a
# second revision is ever added, every aggregate query in queries/ has to start filtering on hs,
# and this is the assertion that will say so.
assert_query "every flow is in one nomenclature" "
    SELECT uniqExact(hs) = 1 FROM \`$DB\`.baci"

# The years in the table are exactly the years the ledger claims, and they are contiguous: a
# missing year in the middle of a panel is the kind of thing that turns into a spurious structural
# break in somebody's regression.
assert_query "the years in the table are the years in the ledger" "
    SELECT (SELECT arraySort(groupUniqArray(year)) FROM \`$DB\`.baci)
         = (SELECT arraySort(groupUniqArray(year)) FROM \`$DB\`.baci_years FINAL)"
assert_query "the panel has no missing years" "
    SELECT max(year) - min(year) + 1 = uniqExact(year) FROM \`$DB\`.baci"
assert_query "the panel starts in 1995 or earlier and ends within three years of now" "
    SELECT min(year) <= 1995 AND max(year) >= toYear(now()) - 3 FROM \`$DB\`.baci"

# Referential integrity. An exporter or product that is not in the code tables is unjoinable and
# therefore invisible in every readable query.
assert_query "every exporter is a known country" "
    SELECT count() = 0 FROM \`$DB\`.baci
    WHERE exporter NOT IN (SELECT country_code FROM \`$DB\`.baci_countries)"
assert_query "every importer is a known country" "
    SELECT count() = 0 FROM \`$DB\`.baci
    WHERE importer NOT IN (SELECT country_code FROM \`$DB\`.baci_countries)"
assert_query "every product is in the nomenclature" "
    SELECT count() = 0 FROM \`$DB\`.baci AS b
    WHERE (b.hs, b.product) NOT IN (SELECT (hs, product) FROM \`$DB\`.baci_products)"

# The leading zero. 347 of the 5,022 HS6 codes begin with 0, and if the column were ever read as
# a number they would silently become five-character codes matching nothing. Checking the code
# table alone is not enough - the referential check above would still pass if BOTH sides lost the
# zero - so this checks the width of the codes actually used by flows.
assert_query "product codes are six characters wide" "
    SELECT countIf(length(product) != 6) = 0 FROM \`$DB\`.baci_products"
assert_query "flows still use the leading-zero products" "
    SELECT countIf(startsWith(product, '0')) > 0 AND countIf(length(product) != 6) = 0
    FROM (SELECT DISTINCT product FROM \`$DB\`.baci)"
assert_query "live animals and coffee are still chapter 01 and 09" "
    SELECT (SELECT count() FROM \`$DB\`.baci_products WHERE startsWith(product, '01')) > 0
       AND (SELECT count() FROM \`$DB\`.baci_products WHERE startsWith(product, '09')) > 0"

# Values. BACI publishes thousands of USD and metric tons, both strictly positive where present.
assert_query "every value is finite and positive" "
    SELECT countIf(isNaN(value) OR NOT isFinite(value) OR value <= 0) = 0 FROM \`$DB\`.baci"
assert_query "quantities, where given, are finite and not negative" "
    SELECT countIf(isNaN(quantity) OR NOT isFinite(quantity) OR quantity < 0) = 0
    FROM \`$DB\`.baci WHERE quantity IS NOT NULL"
# Exactly zero is allowed, barely. Eight flows in 252 million have a tonnage of 0 - CEPII rounds
# quantities to three decimals and a few consignments weigh less than half a kilogram - and the
# source CSVs carry the zero, so this is upstream rather than a parse dropping a digit. A
# thousand of them would not be rounding, it would be blanks being read as zeroes, which is the
# mistake the Nullable column exists to prevent.
assert_query "a zero tonnage is a rounding artefact, not a pattern" "
    SELECT countIf(quantity = 0) < 1000 FROM \`$DB\`.baci WHERE quantity IS NOT NULL"
# Missing quantity is normal - about 2.5% of flows - but all of them missing would mean the
# column stopped parsing, and none missing would mean blanks were being read as zero.
assert_query "between 0.1% and 15% of flows have no quantity" "
    SELECT countIf(quantity IS NULL) / count() BETWEEN 0.001 AND 0.15 FROM \`$DB\`.baci"

# Nobody trades with themselves in BACI: a flow where exporter = importer would mean the
# reconciliation had folded a country's internal statistics into international trade.
assert_query "no country exports to itself" "
    SELECT count() = 0 FROM \`$DB\`.baci WHERE exporter = importer"
# Scoped to one year, because uniqExact over 258 million five-column tuples wants more than the
# 8 GB a monitor query is allowed - and a check that needs more than that is a check written
# wrong. Nothing is lost: double-loading a year is what this dataset could actually do to itself,
# and the three ledger equalities above catch that exactly (the table holds the ledger's sum,
# every year loaded exactly its file's line count, and a year appears once). A duplicate inside a
# single CEPII file would be CEPII's, and one year is a fair sample for it.
assert_query "no flow is duplicated within the newest year" "
    WITH (SELECT max(year) FROM \`$DB\`.baci) AS y
    SELECT count() = uniqExact((exporter, importer, product))
    FROM \`$DB\`.baci WHERE year = y"

# Anchors against the outside world. World merchandise trade was about 24 trillion USD in 2022
# by WTO's count, and BACI should land in the same neighbourhood - wide bands, because BACI is
# reconciled and excludes services, so it is not the WTO number, just the same order of thing.
# This is the check that the thousands-of-dollars unit has not quietly become dollars.
assert_query "world trade in 2022 is between 15 and 35 trillion USD" "
    SELECT sum(value) * 1000 BETWEEN 15e12 AND 35e12 FROM \`$DB\`.baci WHERE year = 2022"
assert_query "China is among the three largest exporters in 2022" "
    SELECT has((SELECT groupArray(exporter) FROM
                 (SELECT exporter FROM \`$DB\`.baci WHERE year = 2022
                  GROUP BY exporter ORDER BY sum(value) DESC LIMIT 3)), 156)"
assert_query "trade grew between 2000 and 2022" "
    SELECT (SELECT sum(value) FROM \`$DB\`.baci WHERE year = 2022)
         > (SELECT sum(value) FROM \`$DB\`.baci WHERE year = 2000) * 2"

monitor_finish
