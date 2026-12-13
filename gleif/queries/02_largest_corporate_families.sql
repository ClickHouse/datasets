-- The largest corporate families by number of subsidiaries that report the group as their
-- ultimate parent: Morgan Stanley (1,017 LEI-holding subsidiaries in 43 countries on 2026-11-28),
-- Bank of America, Citigroup, Siemens (72 countries), Goldman Sachs, BNP Paribas.
--
-- Only subsidiaries that hold an LEI themselves are counted, and in practice that means the
-- ones that trade in financial markets - which is why banks lead and a retailer with thousands of
-- shops does not appear. The relationship is reported by the child and corroborated against
-- accounts filings by the issuing organisation; the parent does not have to agree.
SELECT
    p.legal_name AS ultimate_parent,
    p.legal_country AS parent_country,
    count() AS subsidiaries,
    uniqExact(c.legal_country) AS countries,
    topK(5)(c.legal_country) AS top_countries
FROM gleif_relationships AS r
JOIN gleif_lei AS p ON p.lei = r.end_lei
JOIN gleif_lei AS c ON c.lei = r.start_lei
WHERE r.relationship_type = 'IS_ULTIMATELY_CONSOLIDATED_BY'
  AND r.relationship_status = 'ACTIVE'
GROUP BY ultimate_parent, parent_country
ORDER BY subsidiaries DESC
LIMIT 1000;
