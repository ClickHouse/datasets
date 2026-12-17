-- Administrative boundaries by level (2 is countries, 4 states or regions, 8 municipalities in most countries), and the ways that outline them.
SELECT admin_level, count() AS boundaries, sum(countEqual(members.type, 'way')) AS outline_ways
FROM osm_relations WHERE boundary = 'administrative'
GROUP BY admin_level ORDER BY toUInt8OrZero(admin_level), admin_level;
