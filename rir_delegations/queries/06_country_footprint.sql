-- How much address space each country's organisations hold, as the registries record it. This is
-- a registration fact about the holder, not a statement about where the addresses are used.
SELECT country,
       formatReadableQuantity(sumIf(value, resource_type = 'ipv4')) AS ipv4_addresses,
       countIf(resource_type = 'ipv6') AS ipv6_blocks,
       countIf(resource_type = 'asn') AS asn_blocks
FROM rir_delegations
WHERE snapshot_date = (SELECT max(snapshot_date) FROM rir_delegations)
  AND status IN ('allocated', 'assigned') AND country != ''
GROUP BY country ORDER BY sumIf(value, resource_type = 'ipv4') DESC LIMIT 1000;
