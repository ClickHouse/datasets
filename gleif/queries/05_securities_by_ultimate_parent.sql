-- Which corporate groups issue the most securities: ISINs mapped to their issuer's LEI (ANNA's
-- mapping file), then up the ownership chain to the issuer's ultimate parent.
--
-- BNP Paribas leads with 945,000 ISINs through 53 issuing entities, then Societe Generale, Goldman
-- Sachs, Morgan Stanley and Vontobel. These are structured products - warrants, certificates,
-- turbos - issued by the thousand a day, not shares or bonds. An issuer with no reported parent
-- counts as its own.
SELECT
    p.legal_name AS ultimate_parent,
    count() AS isins,
    uniqExact(m.lei) AS issuing_entities
FROM gleif_lei_mappings AS m
LEFT JOIN
(
    SELECT start_lei, end_lei FROM gleif_relationships
    WHERE relationship_type = 'IS_ULTIMATELY_CONSOLIDATED_BY' AND relationship_status = 'ACTIVE'
) AS r ON r.start_lei = m.lei
JOIN gleif_lei AS p ON p.lei = if(r.end_lei = '', m.lei, r.end_lei)
WHERE m.scheme = 'ISIN'
GROUP BY ultimate_parent
ORDER BY isins DESC
LIMIT 1000
SETTINGS join_use_nulls = 0;
