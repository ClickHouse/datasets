-- Every certificate issued for a domain and everything under it: the names, who issued it, when it was
-- first logged and until when it is valid. The table is ordered by the reversed name, so this reads a
-- few granules out of billions of rows.
SELECT domain, issuer, min(first_logged) AS logged, any(not_before) AS valid_from, not_after AS valid_to, serial
FROM certificate_transparency_domains
WHERE domain_reversed = 'com.clickhouse' OR startsWith(domain_reversed, 'com.clickhouse.')
GROUP BY domain, issuer, not_after, serial
ORDER BY logged DESC
LIMIT 1000;
