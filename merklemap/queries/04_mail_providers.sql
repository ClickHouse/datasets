-- Where mail for these domains goes: the provider behind the lowest-preference MX of each domain
-- that publishes one. Google and Microsoft come first by a distance.
SELECT cutToFirstSignificantSubdomain(trimRight(splitByChar(' ', arraySort(values)[1])[2], '.')) AS mail_provider,
       uniq(domain) AS domains,
       bar(domains, 0, 10000000, 40) AS chart
FROM merklemap_dns
WHERE type = 'MX' AND error = '' AND notEmpty(values) AND hostname = domain
GROUP BY mail_provider
ORDER BY domains DESC
LIMIT 1000;
