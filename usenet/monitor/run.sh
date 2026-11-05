#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows usenet_articles 2000000
assert_min_rows usenet_tapes 100

assert_query "the table holds what the tape ledger says was loaded" "
    SELECT (SELECT count() FROM \`$DB\`.usenet_articles)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.usenet_tapes FINAL)"
assert_query "every article file found on a tape became a row" "
    SELECT countIf(articles != rows_loaded) = 0 FROM \`$DB\`.usenet_tapes FINAL"
assert_query "a tape is recorded once" "
    SELECT count() = uniqExact(tape) FROM \`$DB\`.usenet_tapes FINAL"

# THE GROUP COMES FROM THE HEADER, NOT THE PATH, and this is the assertion that enforces it.
# An earlier version derived it from the directory and invented 25,129 newsgroups - `b1.advising`
# for a group called `advising` - because the archive interposes a volume directory on some
# tapes and not others. Usenet had a few thousand groups in 1991, not twenty-five thousand.
assert_query "the number of newsgroups is the few thousand Usenet actually had" "
    SELECT uniqExact(newsgroup) BETWEEN 500 AND 8000 FROM \`$DB\`.usenet_articles"
assert_query "the primary group is always one of the groups in the header" "
    SELECT countIf(newsgroup != '' AND NOT has(newsgroups, newsgroup)) = 0 FROM \`$DB\`.usenet_articles"
# Almost every group name, not every one. Six of the 2,649 are malformed in the source and are
# worth keeping as they are: an email address someone typed into the Newsgroups header, two
# names containing literal backspace characters - `triangle.grpah\b\b\baphics`, where the poster
# typo'd and corrected it inline on a 1980s terminal - and a couple space-separated instead of
# comma-separated. They are artefacts of the period, not of the parse.
assert_query "almost every group name looks like a group name" "
    SELECT countIf(NOT match(newsgroup, '^[a-zA-Z0-9][a-zA-Z0-9+._-]*\$')) <= 25
    FROM (SELECT DISTINCT newsgroup FROM \`$DB\`.usenet_articles WHERE newsgroup != '')"
assert_query "almost every article has a Newsgroups header" "
    SELECT countIf(newsgroup = '') / count() < 0.02 FROM \`$DB\`.usenet_articles"
assert_query "about a fifth of articles are crossposted" "
    SELECT countIf(length(newsgroups) > 1) / count() BETWEEN 0.05 AND 0.4 FROM \`$DB\`.usenet_articles"

# DATES. The archive is 1982-1991 and most of it is dated, but 1980s clocks were wrong often
# enough that a handful land decades out. A zero date marks "could not be parsed" and must stay
# a small minority, or the Date parsing has broken.
assert_query "most articles are dated" "
    SELECT countIf(date > toDateTime('1979-01-01 00:00:00')) / count() > 0.95 FROM \`$DB\`.usenet_articles"
assert_query "the dated articles are overwhelmingly from Usenet's first decade" "
    SELECT countIf(date >= toDateTime('1979-01-01 00:00:00') AND date < toDateTime('1995-01-01 00:00:00'))
         / countIf(date > toDateTime('1979-01-01 00:00:00')) > 0.99
    FROM \`$DB\`.usenet_articles"
assert_query "the archive starts in the early eighties" "
    SELECT min(date) < toDateTime('1984-01-01 00:00:00')
    FROM \`$DB\`.usenet_articles WHERE date > toDateTime('1979-01-01 00:00:00')"

# THE UUCP PATH is what this archive has that nothing else does. If it stopped being populated
# the dataset would lose the thing that makes it a record of the pre-internet network.
assert_query "most articles carry their UUCP bang path" "
    SELECT countIf(route != '') / count() > 0.9 FROM \`$DB\`.usenet_articles"
assert_query "the bang paths are bang paths" "
    SELECT countIf(position(route, '!') = 0) / countIf(route != '') < 0.05 FROM \`$DB\`.usenet_articles"
assert_query "utzoo is in the path of most articles, since utzoo kept the tapes" "
    SELECT countIf(position(route, 'utzoo') > 0) / countIf(route != '') > 0.5 FROM \`$DB\`.usenet_articles"

# Threading and content.
assert_query "a substantial share of articles are replies" "
    SELECT countIf(length(references) > 0) / count() BETWEEN 0.1 AND 0.8 FROM \`$DB\`.usenet_articles"
assert_query "articles have senders and bodies" "
    SELECT countIf(\`from\` = '') / count() < 0.05 AND countIf(body = '') / count() < 0.1
    FROM \`$DB\`.usenet_articles"
# The groups that should dominate a 1980s computing archive.
assert_query "the comp hierarchy is the largest" "
    SELECT (SELECT countIf(startsWith(newsgroup, 'comp.')) FROM \`$DB\`.usenet_articles)
         > (SELECT countIf(startsWith(newsgroup, 'rec.')) FROM \`$DB\`.usenet_articles)"

################################################################################
# The text spool, 2003-2021. These run only once it has been loaded: populate takes days and
# the checks would otherwise fail for all of them. The ledger is the authority on what is in
# the table, so the first check is that the two still agree.
################################################################################
if [ "$(ch_query "SELECT count() FROM \`$DB\`.usenet_text_tarballs")" -gt 0 ]; then

assert_query "the spool table holds what the tarball ledger says was loaded" "
    SELECT (SELECT count() FROM \`$DB\`.usenet_text_articles)
         = (SELECT sum(articles) FROM \`$DB\`.usenet_text_tarballs)"
assert_query "a tarball is recorded once" "
    SELECT count() = uniqExact(item || '/' || tarball) FROM \`$DB\`.usenet_text_tarballs"

# SPOOL_GROUP COMES FROM THE PATH AND HIERARCHY FROM THE TARBALL, so every group must sit
# under its own hierarchy. If it stops doing so the path has been read wrongly - which is the
# mistake that invented 25,129 newsgroups on the tapes.
assert_query "every group sits under the hierarchy of the tarball it came from" "
    SELECT countIf(spool_group != hierarchy AND NOT startsWith(spool_group, hierarchy || '.')) = 0
    FROM (SELECT DISTINCT hierarchy, spool_group FROM \`$DB\`.usenet_text_articles)"
assert_query "the spool is overwhelmingly dated, and dated in its own period" "
    SELECT countIf(date = 0) / count() < 0.05
       AND countIf(date >= toDateTime('2000-01-01 00:00:00')) / countIf(date != 0) > 0.95
    FROM \`$DB\`.usenet_text_articles"
assert_query "articles have message ids, senders and groups" "
    SELECT countIf(message_id = '') / count() < 0.05
       AND countIf(\`from\` = '') / count() < 0.05
       AND countIf(empty(newsgroups)) / count() < 0.05
    FROM \`$DB\`.usenet_text_articles"
# The wire protocol's line ending is stripped on load; if it comes back, every multi-line
# pattern in every query against this table silently stops matching.
assert_query "bodies carry no CRLF - the transport's line ending is stripped on load" "
    SELECT countIf(position(body, '\r\n') > 0) / count() < 0.01 FROM \`$DB\`.usenet_text_articles"
# RFC 2047 encoded-words are decoded on load. A few survive in malformed spam, not many.
assert_query "subjects are decoded, not left as encoded-words" "
    SELECT countIf(match(subject, '=\\\\?[A-Za-z0-9-]+\\\\?[BbQq]\\\\?')) / count() < 0.01
    FROM \`$DB\`.usenet_text_articles"

fi

monitor_finish
