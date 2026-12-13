-- Reverse lookup: which hostnames resolved to one address. There is no sort key for this, so the
-- bloom filter index on `values` does the work, skipping the granules that cannot hold the address.
SELECT domain, count() AS hostnames, groupArray(5)(hostname) AS examples
FROM merklemap_dns
WHERE type = 'A' AND has(values, '76.76.21.21')
GROUP BY domain
ORDER BY hostnames DESC
LIMIT 1000;
