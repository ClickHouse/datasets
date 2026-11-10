-- A census of every URL free software packaging points at: 12.3 million of them, counted by
-- what the checker found.
--
-- Two filters have to be right or the answer is wrong by millions.
--
-- The first: Repology checks a sample, not everything. An unchecked link is recorded as `-2`,
-- *out of sample*, and that is the commonest value in the table - 6,994,681 of the 12,305,820.
-- `-1` is skipped and `-4` is a scheme the checker does not speak. Only a code above zero, or
-- one of Repology's error codes at -100 and below, is a verdict.
--
-- The second: the checker tries IPv6 first, and when that works it does not try IPv4 at all -
-- it writes `-3`, *satisfied with IPv6 success*, into `ipv4_status`. 2,725,408 links are in
-- that state, so counting `ipv4_status = 200` finds 1.6 million live URLs and misses 2.7
-- million more. The effective status is the IPv6 one wherever IPv4 says -3, which is what the
-- WITH clause reconstructs.
--
-- What comes out: 89% of the checked links answer and 4% are 404 and gone for good. Another
-- 4% is some other 4xx, which is mostly a forge rate-limiting the checker rather than anything
-- being wrong - 429 is the commonest code in that bucket. The last 2.5% is the slow death:
-- DNS entries gone, hosts that stopped listening, certificates nobody renewed.
WITH if(ipv4_status = -3, ipv6_status, ipv4_status) AS status
SELECT multiIf(status = 200,                      'answers',
               status = 404,                      '404 gone',
               status BETWEEN 300 AND 399,         '3xx redirect',
               status BETWEEN 400 AND 499,         '4xx refused',
               status BETWEEN 500 AND 599,         '5xx broken',
               status = -100,                      'timed out',
               status BETWEEN -299 AND -200,       'DNS gone',
               status BETWEEN -399 AND -300,       'nothing listening',
               status BETWEEN -599 AND -500,       'TLS broken',
                                                   'other') AS verdict,
       count() AS links,
       round(100 * count() / sum(count()) OVER (), 2) AS pct,
       sum(refcount) AS packages_pointing,
       countIf(ipv6_status = 200) AS reachable_over_ipv6
FROM repology_links
WHERE status > 0 OR status <= -100
GROUP BY verdict
ORDER BY links DESC;
