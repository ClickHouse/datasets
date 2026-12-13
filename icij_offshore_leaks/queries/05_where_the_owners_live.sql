-- Where the people behind the companies live, and where they put their companies. Each officer's
-- countries (from their address in the leaked files) against the jurisdictions of the entities
-- they are an officer of.
--
-- Malta and the British Virgin Islands lead because their registries are in the data whole, local
-- nominee directors included. Then Singapore, Indonesia, Thailand, China and Hong Kong, almost all
-- through the British Virgin Islands and Samoa; British and American officers go to Bermuda and
-- Malta - the Appleby files.
SELECT
    country AS officer_country,
    uniqExact(r.node_id_end) AS entities,
    count() AS officer_roles,
    topK(3)(e.jurisdiction_description) AS companies_in
FROM icij_offshore_leaks_relationships AS r
JOIN icij_offshore_leaks_nodes AS o ON o.node_id = r.node_id_start AND o.node_type = 'officer'
JOIN icij_offshore_leaks_nodes AS e ON e.node_id = r.node_id_end AND e.node_type = 'entity'
ARRAY JOIN o.countries AS country
WHERE r.rel_type = 'officer_of'
GROUP BY officer_country
ORDER BY entities DESC
LIMIT 1000;
