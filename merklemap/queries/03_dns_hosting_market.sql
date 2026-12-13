-- Who runs the authoritative DNS of the certificate-holding internet: the registrable domain of
-- each name server, counted over distinct domains rather than hostnames, so that one zone with a
-- million subdomains counts once.
SELECT cutToFirstSignificantSubdomain(trimRight(ns, '.')) AS dns_provider,
       uniq(domain) AS domains,
       bar(domains, 0, 30000000, 40) AS chart
FROM merklemap_dns
ARRAY JOIN values AS ns
WHERE type = 'NS' AND error = ''
GROUP BY dns_provider
ORDER BY domains DESC
LIMIT 1000;
