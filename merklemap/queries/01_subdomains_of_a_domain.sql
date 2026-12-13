-- Every name under one registrable domain that appeared in a certificate, and where it pointed in
-- October 2024. The table is sorted by domain, so this reads a handful of granules out of billions
-- of rows; filtering on hostname alone would read the whole hostname column.
SELECT hostname, groupArrayIf(arrayStringConcat(values, ' '), type = 'A')[1] AS a, any(cname) AS cname,
       groupArrayIf(arrayStringConcat(values, ' '), type = 'MX')[1] AS mx
FROM merklemap_dns
WHERE domain = 'clickhouse.com'
GROUP BY hostname
ORDER BY hostname
LIMIT 1000;
