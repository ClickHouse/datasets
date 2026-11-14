#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

assert_min_rows chronicling_america_pages 1000000
assert_min_rows chronicling_america_batches 100

# The ledger records what each batch parsed; the table holds what was inserted. These
# disagreeing means a batch was half-loaded, which with no partitions is the one failure the
# loader cannot undo by itself.
assert_query "the table holds what the ledger counted" "
    SELECT (SELECT count() FROM \`$DB\`.chronicling_america_pages)
         = (SELECT sum(pages) FROM \`$DB\`.chronicling_america_batches FINAL)"
assert_query "a batch is loaded once" "
    SELECT count() = uniqExact(batch) FROM \`$DB\`.chronicling_america_batches FINAL"

# The archive is 3,064 batch tarballs. Nothing else here notices a load that stopped early -
# every other check is satisfied by a tenth of the archive - so this is the one that says the
# collection is still short. The Library adds batches as partners finish digitising, so the
# floor is the count rather than equality.
# Against the Library's own listing, not against a number written down once. The constant here
# was 3,064 and the archive now offers 3,058: batches are withdrawn as well as added - a
# partner's scan is replaced, or pulled - so a fixed floor goes red for the one reason this
# check is not interested in. One request, and if the Library will not answer it the check is
# skipped rather than failed, because a listing that cannot be fetched says nothing about what
# is loaded. ca_batches dies on an empty listing, which is why this runs it in a subshell.
published="$(ca_batches 2>/dev/null | grep -c . || true)"
if [ "${published:-0}" -gt 0 ]; then
    assert_query "every batch the Library publishes is loaded" "
        SELECT count() >= $published FROM \`$DB\`.chronicling_america_batches FINAL"
else
    warn "the Library would not list its batches; skipping the coverage check"
fi

# The National Digital Newspaper Program's own boundaries. Nothing in the archive predates the
# first American newspapers, and copyright is why it stops in 1963.
assert_query "dates fall inside the programme's range" "
    SELECT min(date) >= '1690-01-01' AND max(date) <= '1964-12-31'
    FROM \`$DB\`.chronicling_america_pages"
# page is the seq-N of the source path, and seq numbering starts at 1 everywhere except one
# page of the 29 November 1906 San Francisco Call, which the archive files under seq-0. The
# text is there and is a real page, so this is the archive's quirk rather than a bad parse;
# the check allows one such page and still catches a parse that lost the number.
assert_query "page and edition numbers are sane" "
    SELECT countIf(page = 0) <= 1 AND countIf(page > 1000) = 0
       AND countIf(edition = 0 OR edition > 20) = 0
    FROM \`$DB\`.chronicling_america_pages"
# An LCCN written since 2001 has no alphabetic prefix at all - `2016270563` is a real one, and
# 1.75% of the pages here carry that form. The old pattern required two letters and called them
# malformed.
assert_query "lccns look like lccns" "
    SELECT countIf(NOT match(lccn, '^[a-z]{0,3}[0-9]+$')) / count() < 0.01
    FROM \`$DB\`.chronicling_america_pages"

# Every page is stored twice upstream, as text and as ALTO XML, and the thing to guard against
# is a change that starts loading the wrong one. The test is for the ALTO declaration, not for
# a leading '<': 62 of the first 41,193 pages genuinely begin with one, because an angle
# bracket is what the OCR makes of a printer's mark at the edge of a column.
assert_query "pages carry text, not the ALTO" "
    SELECT countIf(empty(text)) / count() < 0.02
       AND countIf(startsWith(ltrim(text), '<?xml')) = 0
       AND countIf(position(text, '<String CONTENT=') > 0) = 0
    FROM \`$DB\`.chronicling_america_pages"
assert_query "a page is about a page's worth of words" "
    SELECT quantile(0.5)(length(text)) BETWEEN 1000 AND 60000
    FROM \`$DB\`.chronicling_america_pages"

monitor_finish
