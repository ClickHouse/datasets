-- Share of top-level domains in the top million over the years.
SELECT toYear(date) AS year, topLevelDomain(domain) AS tld, count() / uniqExact(date) AS avg_domains FROM cisco_umbrella WHERE toDayOfMonth(date) = 1 AND rank > 0 GROUP BY year, tld ORDER BY year, avg_domains DESC LIMIT 5 BY year;
