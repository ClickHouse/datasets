-- The IPv4 runout, as the registries themselves recorded it: free address space on the first day
-- of each year. APNIC hit its last /8 in 2011, RIPE NCC in 2012, ARIN in 2015.
SELECT toYear(snapshot_date) AS year, registry,
       formatReadableQuantity(sumIf(value, status = 'available')) AS available_addresses
FROM rir_delegations
WHERE resource_type = 'ipv4' AND toDayOfYear(snapshot_date) = 1
GROUP BY year, registry ORDER BY year, registry;
