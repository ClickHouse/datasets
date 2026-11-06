-- What the annotators recorded, and how often. The tags are where the meaning is: 1801 and 1802
-- are accurate and not, which is how a completed pass is told from a misplaced one.
--
-- The ARRAY JOIN alias is `tag_id` and not `tag`, because `SELECT t.tag AS tag` would define an
-- alias of that name for the whole SELECT list and shadow it - the join condition then compares
-- t.tag with itself and every tag comes back with the same count.
SELECT t.tag AS tag,
       t.label AS label,
       count() AS events
FROM soccer_events AS e
ARRAY JOIN e.tags AS tag_id
INNER JOIN soccer_tags AS t ON t.tag = tag_id
GROUP BY t.tag, t.label
ORDER BY events DESC
LIMIT 60;
