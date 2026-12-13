-- The entities that the most sanctions lists agree on. OpenSanctions merges the same person or
-- organisation across sources, so an entity's datasets are the lists that name it. The top is
-- entirely terrorist organisations designated by the UN Security Council, which every member
-- state's list then repeats: Al-Qaida on 31 lists, ISIL on 30, Boko Haram on 28.
SELECT
    caption,
    schema,
    length(lists) AS on_lists,
    properties['country'] AS countries,
    lists
FROM
(
    SELECT caption, schema, properties,
           arrayFilter(d -> has((SELECT groupArray(name) FROM opensanctions_datasets
                                 WHERE has(tags, 'list.sanction')), d), datasets) AS lists
    FROM opensanctions_entities
    WHERE target
)
ORDER BY on_lists DESC
LIMIT 1000;
