-- Where a few domains have stood in the link graph of the web, release by release since 2017.
-- Harmonic centrality rewards being close to everything else, which link farms cannot fake
-- cheaply, so the rank moves slowly and the moves mean something: a rebrand (twitter.com and
-- x.com), a site that is linked less over time, one that is linked more. n_hosts is how many
-- hosts of the domain the graph saw, NULL in the 2017 releases.
SELECT
    release,
    arrayStringConcat(arrayReverse(splitByChar('.', domain_rev)), '.') AS domain,
    harmonicc_pos,
    pr_pos,
    n_hosts
FROM common_crawl_domain_ranks
WHERE domain_rev IN ('com.twitter', 'com.x', 'com.clickhouse', 'org.wikipedia', 'com.myspace')
ORDER BY domain, release;
