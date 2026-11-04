-- Domains with the most reverse-DNS names pointing at them (the big hosters and ISPs).
SELECT cutToFirstSignificantSubdomain(domain) AS d, count() AS ips FROM rdns WHERE time = (SELECT max(time) FROM rdns) AND domain != '' GROUP BY d ORDER BY ips DESC LIMIT 1000;
