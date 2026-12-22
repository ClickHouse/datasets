#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows arxiv_papers 2000000

# FINAL. arxiv_papers is a ReplacingMergeTree(retrieved_at) keyed on id, and the harvest
# re-delivers records across OAI-PMH resumption tokens, so before the merges catch up there
# are duplicate rows and no duplicate papers: 3,300,175 rows against 3,252,363 ids today, and
# count() FINAL equals the second exactly. Asserting the raw count makes the answer depend on
# how recently the table was merged, which is not a property of the data.
assert_query "ids are unique - one row per paper, not per version" "
    SELECT count() = uniqExact(id) FROM \`$DB\`.arxiv_papers FINAL"
assert_query "every paper has a title and an abstract" "
    SELECT countIf(title = '' OR abstract = '') / count() < 0.001 FROM \`$DB\`.arxiv_papers"
assert_query "every paper has at least one category" "
    SELECT countIf(empty(categories)) = 0 FROM \`$DB\`.arxiv_papers"
assert_query "primary_category is the first category" "
    SELECT countIf(primary_category != categories[1]) = 0 FROM \`$DB\`.arxiv_papers"
# Not a floor at arXiv's own launch. 67 records carry a v1 date before August 1991 and they are
# real: physics/9403001 is "Desperately Seeking Superstrings", deposited in 1994 with its 1986
# publication date, and arXiv's OAI record says 1986 too. So the check is that backdating stays
# vanishingly rare, which still catches a parser that starts inventing dates.
assert_query "backdated submissions stay rare, and nothing is from the future" "
    SELECT countIf(created < toDate('1991-08-01')) / count() < 0.001
       AND max(created) <= today() + 1
    FROM \`$DB\`.arxiv_papers WHERE created > toDate('1970-01-02')"
# created and updated are the min and max of the version dates, so this cannot fail on newly
# harvested rows. It stays as a floor against rows stored before that was fixed, when they were
# taken positionally and 14 papers listing a v2 older than their v1 came out backwards.
assert_query "updated is not before created" "
    SELECT countIf(updated < created) / count() < 0.0001 FROM \`$DB\`.arxiv_papers
    WHERE created > toDate('1970-01-02') AND updated > toDate('1970-01-02')"
assert_query "every paper has at least one version" "
    SELECT countIf(length(versions.version) = 0) = 0 FROM \`$DB\`.arxiv_papers"
assert_query "version arrays line up" "
    SELECT countIf(length(versions.version) != length(versions.date)) = 0 FROM \`$DB\`.arxiv_papers"
# Both id schemes must survive: the pre-2007 archive/NNNNNNN and the modern NNNN.NNNNN.
assert_query "both id schemes are present" "
    SELECT countIf(position(id, '/') > 0) > 100000 AND countIf(position(id, '/') = 0) > 1000000
    FROM \`$DB\`.arxiv_papers"
assert_query "the big categories are all here" "
    SELECT count() = 5 FROM (
        SELECT DISTINCT arrayJoin(categories) AS c FROM \`$DB\`.arxiv_papers
        WHERE c IN ('hep-th', 'math.AG', 'cs.LG', 'astro-ph', 'cond-mat.str-el'))"

# arXiv announces on weekdays, and pauses for some days at the end of December.
assert_query "the metadata is fresh" "
    SELECT max(datestamp) >= today() - 10 FROM \`$DB\`.arxiv_papers"

# The full-contents half is optional - it needs a requester-pays bucket - so these only assert
# once something has been loaded.
if [ "$(ch_query "SELECT count() FROM \`$DB\`.arxiv_text")" -gt 0 ]; then
    # A month's tarballs appear in the first week or so of the next month; this allows until about
    # the 25th. yymm sorts wrongly across the century, hence the full year.
    assert_query "last month's full contents have arrived" "
        SELECT max(if(yymm >= '90', '19', '20') || yymm)
            >= formatDateTime(addMonths(today() - 25, -1), '%Y%m')
        FROM \`$DB\`.arxiv_tarballs WHERE papers_loaded > 0"
    assert_query "stored source is non-empty exactly when the format says so" "
        SELECT countIf(format = 'latex' AND source_bytes = 0) = 0
           AND countIf(format = 'pdf-only' AND source_bytes > 0) = 0 FROM \`$DB\`.arxiv_text"
    # 300x, not 20x. submission_bytes is the gzipped submission and source_bytes the text
    # extracted from it, so the ratio is a compression ratio - and LaTeX full of repeated
    # equations compresses far harder than prose. Measured across 3.2 million papers: 58
    # exceed 20x, 12 exceed 40x, and the worst is 217x. A bound of 300 still catches the
    # failure this is for, which is source_bytes being filled in from the wrong field.
    assert_query "the text kept is not absurdly larger than the submission it came from" "
        SELECT countIf(submission_bytes > 0 AND source_bytes > submission_bytes * 300) = 0
        FROM \`$DB\`.arxiv_text"
    assert_query "every source row names a paper in the metadata" "
        SELECT countIf(p.id = '') / count() < 0.02 FROM (
            SELECT DISTINCT id FROM \`$DB\`.arxiv_text LIMIT 10000
        ) AS t LEFT JOIN \`$DB\`.arxiv_papers AS p ON p.id = t.id"
fi
monitor_finish
