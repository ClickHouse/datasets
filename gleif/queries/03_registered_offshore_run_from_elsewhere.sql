-- Incorporated in one place, run from another: for each jurisdiction, the share of its live
-- entities whose headquarters address is in a different country from the registered one.
--
-- The Cayman Islands lead by a distance: 47% of 45,000 Cayman entities give a headquarters
-- outside Cayman, most often the United States and Hong Kong. Then the British Virgin Islands
-- (22%, Hong Kong and Switzerland), the Bahamas, Luxembourg, Panama and Ireland. In most of the
-- world the figure is a few per cent. Branches are left out, since a branch is by definition
-- registered where it is not headquartered.
SELECT
    legal_jurisdiction AS jurisdiction,
    count() AS entities,
    countIf(hq_country != '' AND hq_country != legal_country) AS headquartered_elsewhere,
    round(headquartered_elsewhere / entities, 3) AS share,
    topKIf(3)(hq_country, hq_country != legal_country) AS run_from
FROM gleif_lei
WHERE entity_status = 'ACTIVE' AND entity_category != 'BRANCH'
GROUP BY jurisdiction
HAVING entities > 5000
ORDER BY share DESC
LIMIT 1000;
