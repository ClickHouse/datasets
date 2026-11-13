#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The published scale table is the specification this reconstruction is held to, so the row
# counts are exact rather than approximate - the generator distributes its rounding error so
# that the totals land on these numbers.
assert_query "the three scales have the published row counts" \
    "SELECT groupArray((t, n)) = [('amplab_rankings_1node', 18000000),
                                  ('amplab_rankings_5nodes', 90000000),
                                  ('amplab_rankings_tiny', 1200),
                                  ('amplab_uservisits_1node', 155000000),
                                  ('amplab_uservisits_5nodes', 775000000),
                                  ('amplab_uservisits_tiny', 10000)]
     FROM (SELECT table AS t, sum(rows) AS n FROM system.parts
           WHERE database = '$DB' AND active AND table LIKE 'amplab_%'
           GROUP BY t ORDER BY t)"

for s in tiny 1node 5nodes; do
    # The benchmark's point. pageRank is the page's inbound link count, so it must equal the
    # number of uservisits rows for that URL - queries 2 and 3 join on exactly that, and a
    # generator that drew the two independently would make them meaningless.
    # On a prefix rather than on everything: grouping 775 million rows by a 55-character URL
    # needs a hash table of ninety million strings, which is past the harness's 8 GB cap. URLs
    # are uniform random letters, so `aa%` is a 1-in-676 sample that is not a sample of
    # anything in particular - about 133,000 pages at the largest scale, every one of them
    # checked exactly.
    assert_query "$s: pageRank is the visit count for every page (aa% prefix)" \
        "SELECT count() = 0 FROM
             (SELECT pageURL, pageRank FROM \`$DB\`.\`amplab_rankings_$s\`
              WHERE startsWith(pageURL, 'aa')) AS r
         FULL OUTER JOIN
             (SELECT destinationURL, count() AS n FROM \`$DB\`.\`amplab_uservisits_$s\`
              WHERE startsWith(destinationURL, 'aa') GROUP BY destinationURL) AS u
             ON u.destinationURL = r.pageURL
         WHERE u.n != r.pageRank"
    assert_query "$s: the ranks sum to the number of visits" \
        "SELECT (SELECT sum(pageRank) FROM \`$DB\`.\`amplab_rankings_$s\`)
              = (SELECT count() FROM \`$DB\`.\`amplab_uservisits_$s\`)"
    assert_query "$s: URLs are unique" \
        "SELECT count() = uniqExact(pageURL) FROM \`$DB\`.\`amplab_rankings_$s\`"
    # HiBench's own bounds, which are what the generator reproduces.
    assert_query "$s: avgDuration is 1..99 and every page has at least one link" \
        "SELECT min(avgDuration) >= 1 AND max(avgDuration) <= 99 AND min(pageRank) >= 1
         FROM \`$DB\`.\`amplab_rankings_$s\`"
    assert_query "$s: URL lengths are HiBench's 10 to 100" \
        "SELECT min(length(pageURL)) >= 10 AND max(length(pageURL)) <= 100
         FROM \`$DB\`.\`amplab_rankings_$s\`"
    # Visit.java hard-codes the upper end of the date range at 2012-05-01, which is why this
    # data stops there and why nobody should read a trend into it.
    assert_query "$s: visits fall inside Visit.java's date range" \
        "SELECT min(visitDate) >= toDate('1970-01-01') AND max(visitDate) < toDate('2012-05-01')
         FROM \`$DB\`.\`amplab_uservisits_$s\`"
    assert_query "$s: adRevenue is a fraction and duration is 1..10" \
        "SELECT min(adRevenue) >= 0 AND max(adRevenue) < 1
                AND min(duration) >= 1 AND max(duration) <= 10
         FROM \`$DB\`.\`amplab_uservisits_$s\`"
    assert_query "$s: country and language codes come from the dictionary" \
        "SELECT countIf(NOT match(toString(lCode), '^[A-Z]{3}-[A-Z]{2}\$')) = 0
                AND countIf(substring(toString(lCode), 1, 3) != toString(cCode)) = 0
         FROM (SELECT cCode, lCode FROM \`$DB\`.\`amplab_uservisits_$s\` LIMIT 5000000)"
done

# A rank distribution with a long tail is the only reason the benchmark's aggregation queries
# are interesting. A uniform one would make every grouping the same size.
assert_query "the rank distribution has a long tail" \
    "SELECT max(pageRank) > 50 * avg(pageRank) FROM \`$DB\`.amplab_rankings_1node"

monitor_finish
