-- Hierarchical dictionary: item id -> parent id, over the whole of Hacker News, refreshed incrementally from the
-- hackernews_parent_links table (rows changed since the last refresh). dictGetHierarchy('datasets.hackernews_parents', id) returns
-- [id, parent, grandparent, ..., story]; dictIsIn(...) tests whether an item is inside a thread.
-- (Keys and the hierarchical attribute must be UInt64 in ClickHouse dictionaries; the table columns are UInt32.)
ATTACH DICTIONARY datasets.hackernews_parents UUID '66dcd1b2-ef03-590f-b56e-bf0e8a50e1c4'
(
    id UInt64,
    parent UInt64 HIERARCHICAL
)
PRIMARY KEY id
SOURCE(CLICKHOUSE(DB 'datasets' TABLE 'hackernews_parent_links' UPDATE_FIELD 'update_time' UPDATE_LAG 300))
LAYOUT(HASHED())
LIFETIME(MIN 60 MAX 120);
