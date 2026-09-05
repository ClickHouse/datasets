-- Score trajectory of the highest-scoring story of the last day, from the change history.
WITH (SELECT argMax(id, score) FROM hackernews_changes WHERE update_time >= now() - INTERVAL 1 DAY AND type = 'story') AS best
SELECT update_time, score, descendants FROM hackernews_changes WHERE id = best ORDER BY update_time;
