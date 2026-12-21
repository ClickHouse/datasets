-- Administrative boundaries by level (2 is countries, 4 states or regions, 8 municipalities in most countries), and the ways that outline them.
SELECT toUInt8(admin_level) AS level, count() AS boundaries, sum(countEqual(members.type, 'way')) AS outline_ways
FROM osm_relations WHERE boundary = 'administrative' AND match(admin_level, '^[0-9]{1,2}$')
GROUP BY level ORDER BY level;
