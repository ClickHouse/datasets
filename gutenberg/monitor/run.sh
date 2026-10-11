#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows gutenberg_books 79000
assert_fresh gutenberg_books retrieved_at '14 DAY'
assert_query "the catalogue has one row per book" "
    SELECT count() = uniqExact(book_id) FROM \`$DB\`.gutenberg_books FINAL"
assert_query "Pride and Prejudice is here, with its text" "
    SELECT count() = 1 FROM \`$DB\`.gutenberg_books FINAL
    WHERE book_id = 1342 AND title = 'Pride and Prejudice'
      AND has(authors, 'Austen, Jane') AND length(text) > 100000"
assert_query "most books are in English" "
    SELECT countIf(language = 'en') / count() > 0.7 FROM \`$DB\`.gutenberg_books FINAL"
assert_query "issue dates are plausible" "
    SELECT min(issued) >= toDate32('1971-01-01') AND max(issued) <= today() + 1
    FROM \`$DB\`.gutenberg_books FINAL WHERE issued > toDate32('1971-01-01')"
# The header and footer markers are how a reader finds the work inside Gutenberg's wrapper, so a
# drift in their wording would quietly leave every offset at zero. This check earned its keep: it
# caught the parser matching only '*** START OF TH' when the older files write '***START OF TH'
# with no space, which left 6.8% of books with both offsets at zero and a reader stripping the
# wrapper keeping it. The floor is not zero because ~485 of the oldest files - 0.7% - carry no
# marker at all and begin straight into the text; 5% leaves room for those and still fails if a
# whole form of the marker stops matching.
assert_query "the text carries Gutenberg's markers" "
    SELECT countIf(header_end = 0) / count() < 0.05 FROM \`$DB\`.gutenberg_books FINAL WHERE text != ''"
assert_query "the markers are in order" "
    SELECT countIf(footer_start > 0 AND footer_start <= header_end) = 0
    FROM \`$DB\`.gutenberg_books FINAL WHERE text != ''"
assert_query "reading ease is a Flesch score" "
    SELECT min(reading_ease) > -100 AND max(reading_ease) <= 125
    FROM \`$DB\`.gutenberg_books FINAL WHERE reading_ease IS NOT NULL"
assert_query "a fair share of the catalogue has its text" "
    SELECT countIf(text != '') / count() > 0.5 FROM \`$DB\`.gutenberg_books FINAL"
monitor_finish
