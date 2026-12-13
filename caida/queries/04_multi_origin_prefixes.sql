-- Prefixes announced from more than one AS on the newest snapshot. Anycast looks like this, and
-- so does a hijack; the difference is whether the origins belong to the same organisation.
SELECT IPv6NumToString(prefix_ip) AS prefix, prefix_length, asns, length(asns) AS origins
FROM caida_prefix2as
WHERE family = 4 AND snapshot_date = (SELECT max(snapshot_date) FROM caida_prefix2as)
  AND length(asns) > 1
ORDER BY origins DESC LIMIT 1000;
