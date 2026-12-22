-- All comments below a given comment (any depth) using dictIsIn on the hierarchical dictionary.
--
-- Both subqueries take one row explicitly. `hackernews` is a ReplacingMergeTree keyed on id, and
-- an item Hacker News has just re-reported has two versions in it until the parts merge - which
-- made `root_id = (SELECT root_id FROM hackernews WHERE id = ...)` fail outright with
-- "Scalar subquery returned more than one row" rather than return the wrong answer.
WITH (SELECT id FROM hackernews WHERE type = 'comment' AND time >= now() - INTERVAL 1 DAY
      ORDER BY length(kids) DESC LIMIT 1) AS top_comment
SELECT id, by, time, substring(text, 1, 100) FROM hackernews FINAL
WHERE root_id = (SELECT argMax(root_id, update_time) FROM hackernews WHERE id = top_comment)
  AND dictIsIn('hackernews_parents', id, top_comment)
ORDER BY time LIMIT 1000;
