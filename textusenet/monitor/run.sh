#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows textusenet_articles 1000000
assert_min_rows textusenet_groups 50

# The ledger is the only thing that knows a hierarchy finished. A hierarchy is staged in full,
# moved into the table and recorded in one step, so these must match exactly. This is the check
# that caught the one duplication this dataset has had: four articles of dumm-net.boxwerbung
# loaded twice by the older group-at-a-time loader, visible here as four rows the ledger did not
# account for.
assert_query "the table holds what the ledger says was loaded" "
    SELECT (SELECT count() FROM \`$DB\`.textusenet_articles)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.textusenet_groups FINAL)"
assert_query "every group loaded what the parser found" "
    SELECT countIf(articles != rows_loaded) = 0 FROM \`$DB\`.textusenet_groups FINAL"
assert_query "a group is recorded once" "
    SELECT count() = uniqExact((hierarchy, newsgroup)) FROM \`$DB\`.textusenet_groups FINAL"
# Every article's hierarchy must be one the ledger recorded, or something was loaded by
# something other than this loader.
assert_query "every article belongs to a recorded hierarchy" "
    SELECT count() = 0 FROM \`$DB\`.textusenet_articles
    WHERE hierarchy NOT IN (SELECT hierarchy FROM \`$DB\`.textusenet_groups FINAL)"

# THE DUPLICATION BUG THIS LOADER WAS BORN WITH. The spool interleaves a parent group with its
# children - dk.edb and dk.edb.spil alternate in the stream - and an earlier converter reopened
# each group's output on every visit, delivering 5,041 rows where it had counted 8. The counts
# agreeing above is the direct check; this is the second one, because a group's articles should
# all carry paths under that group's own directory.
assert_query "an article's spool path matches the group it was filed under" "
    SELECT countIf(NOT startsWith(replaceAll(path, '/', '.'), newsgroup)) / count() < 0.5
    FROM \`$DB\`.textusenet_articles WHERE newsgroup != ''"

# Content. These are real Usenet articles, so the same shape as the UTZOO archive.
assert_query "most articles have a Newsgroups header" "
    SELECT countIf(newsgroup = '') / count() < 0.1 FROM \`$DB\`.textusenet_articles"
# Group names are taken from the Newsgroups header exactly as the poster wrote it, and a few
# posters wrote nonsense: a trailing semicolon ('dk.livssyn;'), an email address, a group name
# with Danish letters in it. 50 articles out of dk's 7,002,709. So the two failure modes are
# checked separately rather than averaged into one number.
#
# BY ARTICLE catches a broken parse - if the header extraction went wrong, it goes wrong for
# whole groups at a time and the share of articles moves immediately.
assert_query "articles carry a well-formed group name" "
    SELECT countIf(newsgroup != '' AND NOT match(newsgroup, '^[a-zA-Z0-9][a-zA-Z0-9+._-]*\$')) / count() < 0.001
    FROM \`$DB\`.textusenet_articles"
# BY DISTINCT NAME catches wholesale invention. Deriving the group from the spool path once
# produced 25,129 groups that never existed; a check weighted by articles would barely have
# noticed, because the invented groups were small. Loose, because typo'd names are one-offs and
# so land disproportionately in the distinct count: dk has 29 of 2,237.
assert_query "the distinct group names are not mostly garbage" "
    SELECT countIf(NOT match(newsgroup, '^[a-zA-Z0-9][a-zA-Z0-9+._-]*\$')) / count() < 0.05
    FROM (SELECT DISTINCT newsgroup FROM \`$DB\`.textusenet_articles WHERE newsgroup != '')"
assert_query "the primary group is one of the groups in the header" "
    SELECT countIf(newsgroup != '' AND NOT has(newsgroups, newsgroup)) / count() < 0.05
    FROM \`$DB\`.textusenet_articles"
assert_query "most articles are dated" "
    SELECT countIf(date > toDateTime('1979-01-01 00:00:00')) / count() > 0.9
    FROM \`$DB\`.textusenet_articles"
assert_query "this is the era after the UTZOO tapes end" "
    SELECT median(toYear(date)) >= 1993
    FROM \`$DB\`.textusenet_articles WHERE date > toDateTime('1979-01-01 00:00:00')"
assert_query "articles carry senders and bodies" "
    SELECT countIf(\`from\` = '') / count() < 0.1 AND countIf(body = '') / count() < 0.2
    FROM \`$DB\`.textusenet_articles"
# THE RELAY CHAIN IS GONE FROM THIS SPOOL. The server that wrote it rewrote Path to
# `not-for-mail` - one token, no hops - on 7,002,664 of dk's 7,002,709 articles. So `route` is
# present but empty of information, and asserting "most articles carry a Path" would pass
# forever while telling us nothing.
#
# This asserts the stripping instead. If a hierarchy ever arrives with real bang paths in it
# this FAILS, which is the intended outcome: the dataset would then be able to answer questions
# the docs currently say it cannot, and both this check and those docs need rewriting.
assert_query "the spool's Path headers are still stripped of their relay chain" "
    SELECT countIf(position(route, '!') > 0) / count() < 0.01 FROM \`$DB\`.textusenet_articles"

# alt, comp, news and uk are absent from the archive by construction - the items for those
# letters were never uploaded. If one appeared, the collection has changed and the dataset's
# documented coverage is wrong.
assert_query "the hierarchies the archive does not contain are still absent" "
    SELECT countIf(hierarchy IN ('alt', 'comp', 'news', 'uk')) = 0 FROM \`$DB\`.textusenet_groups FINAL"

monitor_finish
