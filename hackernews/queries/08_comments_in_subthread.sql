-- All comments below a given comment (any depth) using dictIsIn on the hierarchical dictionary.
WITH (SELECT id FROM hackernews WHERE type = 'comment' AND time >= now() - INTERVAL 1 DAY ORDER BY length(kids) DESC LIMIT 1) AS top_comment
SELECT id, by, time, substring(text, 1, 100) FROM hackernews
WHERE root_id = (SELECT root_id FROM hackernews WHERE id = top_comment) AND dictIsIn('hackernews_parents', id, top_comment)
ORDER BY time LIMIT 1000;
