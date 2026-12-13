-- Sanctioned companies and their subsidiaries, through the LEI. OpenSanctions records the
-- Legal Entity Identifier of 10,824 entities (leiCode), and GLEIF's relationship records say
-- which other LEI holders report them as their ultimate parent - across a border, more often
-- than not. Lukoil heads 17, VTB Bank 14 (four of which OpenSanctions does not itself list),
-- Sovcomflot 11 ship-owning companies.
--
-- Joins datasets.gleif_lei and datasets.gleif_relationships (the gleif dataset). An LEI
-- subsidiary is one that holds an LEI and reports the parent; most subsidiaries do neither.
WITH
    sanctioned AS
    (
        SELECT lei, any(caption) AS caption
        FROM opensanctions_entities
        ARRAY JOIN properties['leiCode'] AS lei
        WHERE target AND has(properties['topics'], 'sanction')
        GROUP BY lei
    ),
    known AS (SELECT DISTINCT lei FROM opensanctions_entities ARRAY JOIN properties['leiCode'] AS lei)
SELECT
    s.caption AS sanctioned_parent,
    p.legal_country AS parent_country,
    count() AS lei_subsidiaries,
    countIf(c.lei NOT IN (SELECT lei FROM known)) AS not_in_opensanctions,
    groupUniqArray(c.legal_country) AS subsidiary_countries,
    groupArray(5)(c.legal_name) AS examples
FROM gleif_relationships AS r
JOIN sanctioned AS s ON s.lei = r.end_lei
JOIN gleif_lei AS p ON p.lei = r.end_lei
JOIN gleif_lei AS c ON c.lei = r.start_lei
WHERE r.relationship_type = 'IS_ULTIMATELY_CONSOLIDATED_BY' AND r.relationship_status = 'ACTIVE'
GROUP BY sanctioned_parent, parent_country
ORDER BY lei_subsidiaries DESC
LIMIT 1000;
