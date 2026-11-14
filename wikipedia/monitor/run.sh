#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows wikipedia 50000000
assert_min_rows wikipedia_namespaces 5000
assert_min_rows wikipedia_files 500

assert_query "the table holds what the ledger counted" "
    SELECT (SELECT count() FROM \`$DB\`.wikipedia)
         = (SELECT sum(pages) FROM \`$DB\`.wikipedia_files FINAL)"
# Coverage against the source. Everything else here is satisfied by one wiki, and a backfill
# that stopped would pass all of it.
assert_query "every Wikipedia is loaded" "
    SELECT uniqExact(wiki) >= 360 FROM \`$DB\`.wikipedia_files FINAL"
assert_query "a dump file is loaded once" "
    SELECT count() = uniqExact((wiki, file)) FROM \`$DB\`.wikipedia_files FINAL"
assert_unique wikipedia "wiki, page_id" "a page appears once in its wiki"

# The whole reason for using pages-meta-current. If articles were ever the only namespace,
# the loader has silently switched to the pages-articles dump.
assert_query "the supplementary namespaces are here" "
    SELECT countIf(namespace != 0) / count() > 0.3 FROM \`$DB\`.wikipedia"
assert_query "talk, template, category and user pages all exist" "
    SELECT countIf(namespace = 1) > 0 AND countIf(namespace = 10) > 0
       AND countIf(namespace = 14) > 0 AND countIf(namespace = 2) > 0
    FROM \`$DB\`.wikipedia"
assert_query "English is the largest wiki" "
    SELECT argMax(wiki, n) = 'enwiki' FROM (
        SELECT wiki, count() AS n FROM \`$DB\`.wikipedia GROUP BY wiki)"

# A redirect is a page whose source is a #REDIRECT line and little else; a non-redirect
# article should have real text. Both ends guard the parse.
assert_query "about a fifth of pages are redirects" "
    SELECT countIf(redirect != '') / count() BETWEEN 0.1 AND 0.4 FROM \`$DB\`.wikipedia"
assert_query "articles carry their source" "
    SELECT countIf(text_bytes = 0) / count() < 0.02
    FROM \`$DB\`.wikipedia WHERE namespace = 0 AND redirect = ''"
assert_query "text_bytes matches the text" "
    SELECT countIf(abs(toInt64(text_bytes) - toInt64(lengthUTF8(text))) > length(text)) = 0
    FROM (SELECT text_bytes, text FROM \`$DB\`.wikipedia LIMIT 10000)"
# Wikitext, not rendered HTML: the dump ships source with templates unexpanded. Bounded rather
# than forbidden, because 392 pages of 171 million do start with a doctype or an <html> - people
# paste HTML into wiki pages, and a page in the Template or Help namespace quoting a document is
# the commonest case. What this is for is a loader that has switched to the rendered dump, and
# that would not be 0.0002% of pages.
assert_query "the text is wikitext, not HTML" "
    SELECT countIf(startsWith(text, '<!DOCTYPE') OR startsWith(text, '<html')) / count() < 0.0001
    FROM \`$DB\`.wikipedia"
assert_query "revisions are dated plausibly" "
    SELECT min(revision_time) > '2001-01-01' AND max(revision_time) <= now() + INTERVAL 1 DAY
    FROM \`$DB\`.wikipedia WHERE revision_time > '1971-01-01'"
# Namespace 14 is Category everywhere, under one name or another.
assert_query "every wiki names its namespaces" "
    SELECT countIf(empty(name)) = 0 FROM \`$DB\`.wikipedia_namespaces FINAL
    WHERE namespace = 14"

monitor_finish
