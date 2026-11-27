#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Measured on the release of 2026-10-20: 20,065,182 rows, 7,302,732 sales, six files. The window
# is a fixed five years, so the size moves with the market, not upwards - the bound is loose on
# purpose.
assert_min_rows dvf 15000000
assert_min_rows dvf_files 5

# The ledger counts each file on its own; the table must hold exactly that, file by file.
assert_query "dvf holds, per file, exactly the rows counted in the file" "
    SELECT count() = 0 FROM \`$DB\`.dvf_files AS f
    LEFT JOIN (SELECT source_file, count() AS n FROM \`$DB\`.dvf GROUP BY source_file) AS t USING source_file
    WHERE f.rows != t.n"
assert_query "no rows from a file the ledger does not list" "
    SELECT count() = 0 FROM \`$DB\`.dvf WHERE source_file NOT IN (SELECT source_file FROM \`$DB\`.dvf_files)"

# The window: about five years, ending no more than a year ago (a release covers up to the end of
# the half-year before it, and releases come every six months).
assert_query "the window spans about five years and is less than a year behind" "
    SELECT dateDiff('month', min(date_mutation), max(date_mutation)) BETWEEN 54 AND 66
       AND max(date_mutation) >= today() - INTERVAL 365 DAY
    FROM \`$DB\`.dvf"
assert_query "the release is less than eight months old" "
    SELECT max(published) >= now() - INTERVAL 8 MONTH FROM \`$DB\`.dvf_files"

# The property that every price query depends on: one price per sale.
assert_query "every sale carries one price on all of its rows" "
    SELECT count() = 0 FROM (
        SELECT id_mutation FROM \`$DB\`.dvf GROUP BY id_mutation
        HAVING uniqExact(ifNull(toString(valeur_fonciere), '')) > 1)"
assert_query "every sale has one date" "
    SELECT count() = 0 FROM (
        SELECT id_mutation FROM \`$DB\`.dvf GROUP BY id_mutation HAVING uniqExact(date_mutation) > 1)"

assert_query "97 departments (all but Alsace-Moselle and Mayotte)" "
    SELECT uniqExact(code_departement) BETWEEN 95 AND 99
       AND countIf(code_departement IN ('57', '67', '68', '976')) = 0
    FROM \`$DB\`.dvf"
assert_query "only the six known kinds of mutation" "
    SELECT countIf(nature_mutation NOT IN ('Vente', 'Vente en l''état futur d''achèvement',
        'Vente terrain à bâtir', 'Adjudication', 'Echange', 'Expropriation')) = 0 FROM \`$DB\`.dvf"
assert_query "few rows lack a price (under 2%) or a coordinate (under 5%)" "
    SELECT countIf(valeur_fonciere IS NULL) / count() < 0.02
       AND countIf(latitude IS NULL) / count() < 0.05
    FROM \`$DB\`.dvf"
assert_query "parcel ids are all 14 characters" "
    SELECT countIf(length(id_parcelle) != 14) = 0 FROM \`$DB\`.dvf"

monitor_finish
