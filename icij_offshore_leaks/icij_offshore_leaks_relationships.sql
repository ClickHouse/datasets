-- The three million edges of ICIJ's Offshore Leaks graph: who is an officer (director,
-- shareholder, beneficiary, ...) of which offshore company, which intermediary set it up, where
-- it is registered, and ICIJ's own links between records that are probably the same person or
-- company (same_name_as, similar, same_as, probably_same_officer_as).
--
--     SELECT o.name, r.link, e.name, e.jurisdiction_description
--     FROM datasets.icij_offshore_leaks_relationships AS r
--     JOIN datasets.icij_offshore_leaks_nodes AS o ON o.node_id = r.node_id_start
--     JOIN datasets.icij_offshore_leaks_nodes AS e ON e.node_id = r.node_id_end
--     WHERE r.rel_type = 'officer_of' AND o.name ILIKE '%putin%'
--
-- The direction is start -> end: an officer is officer_of an entity, an entity has a
-- registered_address. `link` is the role as the leaked records put it, `rel_type` the category.
--
-- ICIJ Offshore Leaks Database: the database under the Open Database License 1.0, its contents
-- under CC BY-SA 3.0. Cite the International Consortium of Investigative Journalists.
ATTACH TABLE datasets.icij_offshore_leaks_relationships UUID 'd75b2486-802e-5533-b7be-9ce946f05950'
(
    node_id_start UInt64,
    node_id_end UInt64,
    rel_type LowCardinality(String) COMMENT 'officer_of, intermediary_of, registered_address, connected_to, underlying, same_name_as, same_as, similar, ...',
    link LowCardinality(String) COMMENT 'The role as recorded: director of, shareholder of, beneficiary of, protector of, registered address, ...',
    status LowCardinality(String) COMMENT 'Appointed, Resigned, ... where recorded',
    start_date Nullable(Date32) COMMENT 'Parsed from start_date_text where it is a whole date',
    end_date Nullable(Date32),
    start_date_text LowCardinality(String) COMMENT 'As published: 15-JUN-2006, 1995-06-10, 1996, OCT-2019, 07/04/2005 (day and month order unknown), *',
    end_date_text LowCardinality(String),
    source_id LowCardinality(String) COMMENT 'Empty for 16% of relationships in the export; the nodes at either end always have one',
    leak LowCardinality(String) COMMENT 'Offshore Leaks, Bahamas Leaks, Panama Papers, Paradise Papers, Pandora Papers, or empty'
)
ENGINE = MergeTree
ORDER BY (node_id_start, rel_type, node_id_end)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
