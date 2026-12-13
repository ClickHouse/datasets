-- Sanctioned people whose name matches an officer of an offshore company in ICIJ's Offshore
-- Leaks Database (the icij_offshore_leaks dataset), by most offshore roles. Names are compared
-- as sorted sets of lower-cased words of two letters or more - so "Gutseriev Sait Salam" and
-- "SAIT-SALAM GUTSERIEV" match - and only names of three words or more, against every name and
-- alias OpenSanctions has for the person.
--
-- Sait-Salam Gutseriev, Igor Makarov, Igor Yusufov and Dmitry Bugaenko turn up as officers of
-- dozens of Pandora Papers companies; Rami Makhlouf in the Panama Papers. A match of names is a
-- lead, not an identification: some of these are namesakes, and an alias shared with another
-- person matches them too. Check countries and dates before reading anything into a row.
WITH
    sanctioned AS
    (
        SELECT
            arrayStringConcat(arraySort(arrayFilter(t -> length(t) > 1, splitByNonAlpha(lowerUTF8(n)))), ' ') AS key,
            any(n) AS matched_name,
            any(caption) AS sanctioned_person,
            any(properties['country']) AS country
        FROM opensanctions_entities
        ARRAY JOIN properties['name'] AS n
        WHERE target AND schema = 'Person' AND has(properties['topics'], 'sanction')
        GROUP BY key
        HAVING length(splitByChar(' ', key)) >= 3
    ),
    officers AS
    (
        SELECT
            arrayStringConcat(arraySort(arrayFilter(t -> length(t) > 1, splitByNonAlpha(lowerUTF8(name)))), ' ') AS key,
            node_id, name, leak, countries
        FROM icij_offshore_leaks_nodes
        WHERE node_type = 'officer'
    )
SELECT
    s.sanctioned_person,
    s.country,
    o.name AS officer_name,
    o.countries AS officer_countries,
    o.leak,
    count() AS roles,
    groupUniqArray(5)(e.name) AS entities
FROM officers AS o
JOIN sanctioned AS s USING (key)
JOIN icij_offshore_leaks_relationships AS r ON r.node_id_start = o.node_id AND r.rel_type = 'officer_of'
JOIN icij_offshore_leaks_nodes AS e ON e.node_id = r.node_id_end AND e.node_type = 'entity'
GROUP BY s.sanctioned_person, s.country, officer_name, officer_countries, o.leak
ORDER BY roles DESC
LIMIT 1000;
