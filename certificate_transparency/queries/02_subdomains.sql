-- The names under a domain that have ever had a certificate: the subdomains, as anyone can list them.
SELECT domain, uniq(issuer, serial) AS certificates, min(first_logged) AS first_seen, max(not_after) AS valid_to
FROM certificate_transparency_domains
WHERE startsWith(domain_reversed, 'org.wikipedia.')
GROUP BY domain
ORDER BY certificates DESC
LIMIT 1000;
