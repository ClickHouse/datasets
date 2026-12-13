-- The categories with the most files in them.
--
-- Commons has no tags and no subject index; a file is findable only because somebody put it in
-- a category, and a well-described photograph is in a dozen. The largest ones are therefore
-- not subjects at all - they are the maintenance queues and the license buckets that every
-- upload falls into automatically.
--
-- Filter `type = 'subcat'` instead and the same table is the category *tree*: each row is an
-- edge from a child category to its parent.
SELECT c.category AS category,
       count() AS members,
       countIf(c.type = 'file') AS files,
       countIf(c.type = 'subcat') AS subcategories,
       toDate(min(c.added)) AS oldest_member
FROM commons_categories AS c
GROUP BY category
ORDER BY members DESC
LIMIT 1000;
