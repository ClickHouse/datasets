-- How deep do discussions go? Depth of every comment from the hierarchical dictionary, for one story.
WITH (SELECT argMax(id, descendants) FROM hackernews FINAL WHERE type = 'story' AND time >= now() - INTERVAL 7 DAY) AS story
SELECT length(dictGetHierarchy('hackernews_parents', id)) - 1 AS depth, count() AS comments
FROM hackernews FINAL WHERE root_id = story AND type = 'comment'
GROUP BY depth ORDER BY depth;
