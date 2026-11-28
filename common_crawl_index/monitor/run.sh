#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

L="\`$DB\`.common_crawl_index_files"
C="\`$DB\`.common_crawl_crawls"

# 130 crawls on 2026-11-28, 127 of them with a columnar index.
assert_query "the crawl catalogue is complete" "
    SELECT count() >= 130 AND countIf(warc_files > 0) >= 127 FROM $C"

# The ledger against the table: what every loaded file's own footer says it holds, against what
# the table holds. Measured independently - the ledger rows are the footers' counts, which the
# insert had to match before a file was recorded.
assert_query "the ledger's rows sum to the table's count" "
    SELECT (SELECT sum(rows) FROM $L FINAL WHERE state = 'loaded')
         = (SELECT count() FROM \`$DB\`.common_crawl_index)"
assert_query "no unit has been left between its two ledger writes for more than a day" "
    SELECT countIf(state = 'moving' AND updated < now() - INTERVAL 1 DAY) = 0 FROM $L FINAL"

# The ledger against the source's own listings: every file of cc-index-table.paths.gz, for every
# crawl that ended more than five weeks ago (a new crawl's index appears a few days after it ends,
# and loading ~900 files takes days more).
assert_query "every file of every crawl older than five weeks is loaded" "
    SELECT count() = 0 FROM (
        SELECT c.crawl, c.warc_files + c.robotstxt_files + c.crawldiagnostics_files AS listed, l.files
        FROM $C AS c
        LEFT JOIN (SELECT crawl, count() AS files FROM $L FINAL WHERE state = 'loaded' GROUP BY crawl) AS l
            ON l.crawl = c.crawl
        WHERE c.warc_files > 0 AND c.fetch_to < now() - INTERVAL 35 DAY AND l.files != listed)"
# And against a count published separately: Common Crawl's crawl statistics give the pages of
# every crawl, which is exactly the row count of its warc subset (2,209,567,805 for
# CC-MAIN-2026-47, 1,796,098,643 for CC-MAIN-2013-20, both summed from every file footer). A
# file that loaded short, or twice, shows here.
assert_query "every fully loaded crawl's warc rows equal the pages Common Crawl publishes" "
    SELECT count() = 0 FROM (
        SELECT c.crawl, c.pages, l.rows
        FROM $C AS c
        INNER JOIN (SELECT crawl, sum(rows) AS rows, count() AS files FROM $L FINAL
                    WHERE state = 'loaded' AND subset = 'warc' GROUP BY crawl) AS l ON l.crawl = c.crawl
        WHERE c.pages IS NOT NULL AND l.files = c.warc_files AND l.rows != c.pages)"
# The catalogue itself is rebuilt by every update, so a dead updater shows as a stale catalogue.
# Common Crawl has gone four months between crawls (CC-MAIN-2023-23 to 2023-40).
assert_query "the crawl catalogue is current" "
    SELECT max(fetch_to) > now() - INTERVAL 150 DAY FROM $C"

# Content, on one slice the sort key makes cheap: wikipedia.org is in every crawl.
W="FROM \`$DB\`.common_crawl_index WHERE url_host_registered_domain = 'wikipedia.org'"
assert_query "wikipedia.org is in every loaded crawl" "
    SELECT (SELECT uniqExact(crawl) $W) = (SELECT uniqExact(crawl) FROM $L FINAL WHERE state = 'loaded' AND subset = 'warc')"
# A WARC record has one place in one file. Two rows pointing at the same record are a file loaded
# twice, which the ledger protocol exists to prevent.
assert_query "no record of wikipedia.org appears twice" "
    SELECT count() = uniqExact(warc_filename, warc_record_offset) $W"
assert_query "fetch times fall inside their crawl" "
    SELECT countIf(fetch_time < c.fetch_from - INTERVAL 2 DAY OR fetch_time > c.fetch_to + INTERVAL 2 DAY) = 0
    FROM (SELECT crawl, fetch_time $W) AS i INNER JOIN $C AS c ON c.crawl = i.crawl"
assert_query "every row points into its own crawl's WARC files" "
    SELECT countIf(NOT startsWith(warc_filename, 'crawl-data/' || crawl || '/')) = 0 $W"
assert_query "warc rows are successful fetches and robotstxt rows are robots.txt" "
    SELECT countIf(subset = 'warc' AND fetch_status != 200) <= 0.01 * countIf(subset = 'warc')
       AND countIf(subset = 'robotstxt' AND url_path != '/robots.txt') < 0.05 * greatest(countIf(subset = 'robotstxt'), 1)
       AND countIf(subset NOT IN ('warc', 'robotstxt', 'crawldiagnostics')) = 0 $W"
assert_query "the surt key belongs to the row's registered domain" "
    SELECT countIf(NOT startsWith(url_surtkey, 'org,wikipedia')) = 0 $W"

# Web graph ranks: ledger against table, a ranking per release complete, and fresh.
for level in host domain; do
    assert_query "$level ranks: the ledger's rows sum to the table's count" "
        SELECT (SELECT sum(rows) FROM \`$DB\`.common_crawl_ranks_files FINAL WHERE state = 'loaded' AND level = '$level')
             = (SELECT count() FROM \`$DB\`.common_crawl_${level}_ranks)"
done
# 56 releases on 2026-11-28; the host graph has one more than the domain graph (2017 feb-mar-apr).
assert_query "every web graph release is loaded at both levels" "
    SELECT countIf(level = 'host') >= 56 AND countIf(level = 'domain') >= 55
    FROM \`$DB\`.common_crawl_ranks_files FINAL WHERE state = 'loaded'"
# Releases have come every month since 2024 and every quarter before; five months without one
# is a dead updater or a stopped series.
assert_query "the newest web graph release is less than five months old" "
    SELECT max(last_month) > today() - 150 FROM \`$DB\`.common_crawl_ranks_files FINAL WHERE state = 'loaded'"
assert_query "google.com is ranked in every domain release" "
    SELECT (SELECT uniqExact(release) FROM \`$DB\`.common_crawl_domain_ranks WHERE domain_rev = 'com.google')
         = (SELECT count() FROM \`$DB\`.common_crawl_ranks_files FINAL WHERE state = 'loaded' AND level = 'domain')"
assert_query "host_rev and host are the same name" "
    SELECT countIf(host != arrayStringConcat(arrayReverse(splitByChar('.', host_rev)), '.')) = 0
    FROM \`$DB\`.common_crawl_host_ranks WHERE host_rev LIKE 'org.wikipedia%'"

monitor_finish
