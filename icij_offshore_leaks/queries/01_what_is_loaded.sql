-- What is in the database: nodes by leak and kind, and how current ICIJ says each leak's data is.
--
-- The Paradise Papers are the largest by entity count (290,086) because they include eight
-- whole corporate registries (Malta, Nevis, Aruba, Barbados, the Bahamas, Samoa, the Cook Islands,
-- Lebanon) as well as the files of the law firm Appleby; the Bahamas Leaks are the Bahamas
-- registry, which is why they have so few officers per entity. The Pandora Papers are the newest
-- and, in this database, the smallest. current_through is ICIJ's note for one source of each
-- leak, picked arbitrarily; the valid_until column has it per row.
SELECT
    leak,
    countIf(node_type = 'entity') AS entities,
    countIf(node_type = 'officer') AS officers,
    countIf(node_type = 'intermediary') AS intermediaries,
    countIf(node_type = 'address') AS addresses,
    countIf(node_type = 'other') AS other,
    any(valid_until) AS current_through
FROM icij_offshore_leaks_nodes
GROUP BY leak
ORDER BY entities DESC;
