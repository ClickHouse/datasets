#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# Floors from the 2026-10-31 dump, rounded down. The catalogue only grows; a table well under
# its floor is a truncated download or a broken file, not a purge.
assert_min_rows openlibrary_editions 50000000
assert_min_rows openlibrary_works 35000000
assert_min_rows openlibrary_authors 13000000
assert_min_rows openlibrary_redirects 1800000
assert_min_rows openlibrary_deletes 3700000
assert_min_rows openlibrary_lists 270000
assert_min_rows openlibrary_other 90000
assert_min_rows openlibrary_ratings 1000000
assert_min_rows openlibrary_reading_log 13000000
assert_min_rows openlibrary_covers 14000000
assert_min_rows openlibrary_wikidata 160000

# Every table against the row the ledger wrote for it after its swap. The loads replace rather
# than append, so a mismatch is not a double count: it is a swap that did not finish, or a
# ledger row for a load that failed.
for kind in $OL_KINDS; do
    t="$(ol_table "$kind")"
    assert_query "$t matches its ledger row" "
        SELECT (SELECT rows FROM \`$DB\`.openlibrary_snapshots FINAL WHERE file = '$kind'
                ORDER BY dump DESC, loaded_at DESC LIMIT 1)
             = (SELECT count() FROM \`$DB\`.\`$t\`)"
done
# Open Library has published a dump at the end of every month; the update asks daily. Seventy
# days covers one skipped month and still catches an updater that has stopped.
assert_query "every table is from a recent dump" "
    SELECT min(d) >= today() - 70 FROM (
        SELECT file, max(dump) AS d FROM \`$DB\`.openlibrary_snapshots FINAL GROUP BY file)"
assert_query "every kind has been loaded" "
    SELECT uniqExact(file) = $(wc -w <<<"$OL_KINDS") FROM \`$DB\`.openlibrary_snapshots FINAL"

# One row per record. The dump holds the latest revision of each.
assert_unique openlibrary_editions key
assert_unique openlibrary_works key
assert_unique openlibrary_authors key
assert_unique openlibrary_covers id
assert_unique openlibrary_wikidata qid

# The typed columns are lifted out of doc, and JSONExtract fills a renamed or reshaped field with
# defaults without a word. Each floor is well under what the 2026-10-31 dump gave.
# A handful of records are keyed otherwise - 8 in the 2026-10-31 dump: seven by Internet Archive
# identifier (/books/ia:cihm_87923) and one stray /books/volume. A change of key format would be
# millions, so the bound is loose.
assert_query "edition keys are /books/OL...M keys" "
    SELECT countIf(NOT match(key, '^/books/OL[0-9]+M\$')) <= 20 FROM \`$DB\`.openlibrary_editions"
assert_query "editions have titles" "
    SELECT countIf(title != '') / count() > 0.99 FROM \`$DB\`.openlibrary_editions"
assert_query "editions belong to works" "
    SELECT countIf(notEmpty(works)) / count() > 0.9 FROM \`$DB\`.openlibrary_editions"
assert_query "ISBNs were extracted" "
    SELECT countIf(notEmpty(isbn_13) OR notEmpty(isbn_10)) / count() > 0.4 FROM \`$DB\`.openlibrary_editions"
assert_query "ISBN-13s look like ISBN-13s" "
    SELECT countIf(match(i, '^97[89][0-9]{10}\$')) / count() > 0.95
    FROM \`$DB\`.openlibrary_editions ARRAY JOIN isbn_13 AS i"
assert_query "languages were extracted as codes" "
    SELECT countIf(has(languages, 'eng')) / count() > 0.3 FROM \`$DB\`.openlibrary_editions"
assert_query "publication years are plausible" "
    SELECT countIf(publish_year IS NOT NULL) / count() > 0.8
       AND quantileExact(0.5)(publish_year) BETWEEN 1950 AND 2025
    FROM \`$DB\`.openlibrary_editions"
assert_query "works have authors" "
    SELECT countIf(notEmpty(authors)) / count() > 0.85 FROM \`$DB\`.openlibrary_works"
assert_query "authors have names" "
    SELECT countIf(name != '') / count() > 0.99 FROM \`$DB\`.openlibrary_authors"
assert_query "the column and the document are the same edition" "
    SELECT count() > 1000 AND countIf(JSONExtractString(doc, 'key') != key) = 0
    FROM \`$DB\`.openlibrary_editions WHERE key LIKE '/books/OL1000%'"

# Referential integrity, loosely: the dump is taken table by table over hours, and merges and
# deletions happen in between, so a small share of dangling keys is normal. A large share means
# two tables came from different dumps or a key format changed.
assert_query "edition work keys resolve to works or redirects" "
    SELECT countIf(w NOT IN (SELECT key FROM \`$DB\`.openlibrary_works)
                   AND w NOT IN (SELECT key FROM \`$DB\`.openlibrary_redirects)) / count() < 0.01
    FROM (SELECT works[1] AS w FROM \`$DB\`.openlibrary_editions
          WHERE notEmpty(works) AND key LIKE '/books/OL1%' LIMIT 1000000)"

assert_query "ratings are one to five" "
    SELECT min(rating) = 1 AND max(rating) = 5 FROM \`$DB\`.openlibrary_ratings"
assert_query "the reading log has its four shelves" "
    SELECT arraySort(groupUniqArray(shelf)) = ['Already Read', 'Currently Reading', 'Stopped Reading', 'Want to Read']
    FROM \`$DB\`.openlibrary_reading_log"
assert_query "someone shelved a book in the last two months" "
    SELECT max(date) >= today() - 70 FROM \`$DB\`.openlibrary_reading_log"
assert_query "redirects point somewhere" "
    SELECT countIf(location = '') = 0 FROM \`$DB\`.openlibrary_redirects"
assert_query "the Wikidata documents are entities" "
    SELECT countIf(JSONExtractString(doc, 'id') != qid) = 0
    FROM \`$DB\`.openlibrary_wikidata WHERE qid LIKE 'Q1%'"

monitor_finish
