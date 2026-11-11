-- The MediaWiki `categorylinks` table, with the category name resolved.
--
-- Since MediaWiki 1.43 `categorylinks` stores the category as `cl_target_id`, an id into the
-- `linktarget` table, rather than as a name. The join restores the name here so that the
-- published table needs no second lookup; `linktarget` filtered to namespace 14 is about
-- twelve million rows and builds a small hash table.
SELECT lt.lt_title AS category,
       c.cl_from AS page_id,
       c.cl_type AS type,
       c.cl_sortkey_prefix AS sortkey_prefix,
       parseDateTimeBestEffortOrZero(toString(c.cl_timestamp)) AS added
FROM file('__FILE__', MySQLDump) AS c
INNER JOIN (
    SELECT lt_id, lt_title FROM file('__FILE2__', MySQLDump) WHERE lt_namespace = 14
) AS lt ON c.cl_target_id = lt.lt_id
