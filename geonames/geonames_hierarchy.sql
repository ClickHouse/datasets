-- Which place contains which: 506,325 parent-child edges.
--
-- The administrative tree, mostly - a country contains its regions, a region its districts -
-- plus a few other relation types. This is how you walk from a city up to its country without
-- parsing admin codes, and the only way to do it for places whose admin codes are incomplete.
--
--     -- Everything directly inside France.
--     SELECT g.name, g.feature_code FROM datasets.geonames_hierarchy AS h
--     INNER JOIN datasets.geonames AS g ON g.geonameid = h.child_id
--     WHERE h.parent_id = 3017382 AND h.relation_type = 'ADM'
--
-- IT IS NOT COMPLETE AND NOT A TREE. Most of the 13.5 million places have no edge here at all -
-- the hierarchy covers administrative divisions and notable features, not every stream - and a
-- child can have more than one parent. Walking up from an arbitrary place will usually find
-- nothing; the admin1/admin2 codes on geonames are the fallback, with the join described there.
ATTACH TABLE datasets.geonames_hierarchy UUID '5ca6726a-92e6-5781-bd25-f0af5253a9d3'
(
    parent_id UInt32,
    child_id UInt32,
    relation_type LowCardinality(String)        -- 'ADM' for administrative, and a few others
)
ENGINE = MergeTree
-- No PARTITION BY. 500,000 rows.
ORDER BY (parent_id, child_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
