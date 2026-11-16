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
-- The source names no user on purpose. A CLICKHOUSE dictionary source authenticates even when
-- the table it reads is on the same server - there is no spelling for "use the session that
-- created me" - so this connects as `default` with no password, which is right for a reader
-- attaching the dataset to their own server and wrong for our writer, where `default` has one.
-- lib/common.sh injects a local, read-only, no-password user when it creates this on a writer;
-- see ensure_dict_user there. Without it the dictionary sits in status = FAILED and takes every
-- ALTER on `hackernews` down with it, because root_id's DEFAULT calls dictGetHierarchy.
SOURCE(CLICKHOUSE(DB 'datasets' TABLE 'hackernews_parent_links' UPDATE_FIELD 'update_time' UPDATE_LAG 300))
LAYOUT(HASHED())
LIFETIME(MIN 60 MAX 120);
