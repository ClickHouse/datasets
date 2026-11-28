-- What the targets of OpenSanctions are listed for. A target is an entity that is itself the
-- subject of a list; its topics say which kind. Politically exposed persons (role.pep) are the
-- majority - 707,000 of 1.25 million targets on 2026-11-28 - then politicians (role.pol),
-- debarred contractors, wanted people, and the sanctioned themselves plus the companies linked
-- to or controlled by them (sanction.linked, sanction.control).
--
-- The other 2.7 million entities are not targets: relatives and associates, and the
-- relationship entities - Occupancy (who held which post), Sanction (who listed whom, when),
-- Ownership, Directorship, Family.
SELECT
    topic,
    count() AS targets,
    countIf(schema = 'Person') AS people,
    countIf(schema IN ('Company', 'Organization', 'LegalEntity', 'PublicBody')) AS organisations,
    countIf(schema NOT IN ('Person', 'Company', 'Organization', 'LegalEntity', 'PublicBody')) AS other
FROM opensanctions_entities
ARRAY JOIN properties['topics'] AS topic
WHERE target
GROUP BY topic
ORDER BY targets DESC;
