-- The favourite jurisdictions of each leak. The British Virgin Islands top the Panama Papers
-- (113,648 of 213,634 entities) and the Pandora Papers, and are the largest known jurisdiction of
-- the Offshore Leaks, half of whose entities have none recorded; Panama itself is a distant second
-- in the files of a Panamanian law firm. The Paradise Papers are led by Malta, Nevis and Aruba
-- because those are three of the corporate registries ICIJ obtained whole.
SELECT
    leak,
    jurisdiction_description AS jurisdiction,
    count() AS entities,
    round(100 * entities / sum(entities) OVER (PARTITION BY leak), 1) AS pct_of_leak
FROM icij_offshore_leaks_nodes
WHERE node_type = 'entity'
GROUP BY leak, jurisdiction
ORDER BY leak, entities DESC
LIMIT 5 BY leak;
