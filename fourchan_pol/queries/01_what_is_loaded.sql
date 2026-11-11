-- The three tables, and the window the corpus covers.
--
-- It is closed: the collection ran from 30 June 2016 to 30 November 2019 and the dataset was
-- published in January 2020. Nothing here will ever change, which is why there is no update
-- script and no ledger of dumps - only a record of the chunks the loader read.
SELECT 'posts' AS table, count() AS rows, min(time) AS first, max(time) AS last
FROM fourchan_pol_posts
UNION ALL
SELECT 'threads', count(), min(created), max(created) FROM fourchan_pol_threads
UNION ALL
SELECT 'entities', count(), min(time), max(time) FROM fourchan_pol_entities;
