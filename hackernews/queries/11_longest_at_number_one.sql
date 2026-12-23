-- Stories that held the first place of the front page the longest since April 2024. Every snapshot counts for the time
-- until the next one, up to five minutes, so an hour without snapshots does not count as an hour at the top.
SELECT id, any(title) AS title, any(score) AS points, round(sum(seconds) / 3600, 1) AS hours_at_number_one
FROM (
    SELECT ids[1] AS id,
           least(300, dateDiff('second', update_time, leadInFrame(update_time, 1, update_time)
               OVER (ORDER BY update_time ROWS BETWEEN CURRENT ROW AND UNBOUNDED FOLLOWING))) AS seconds
    FROM hackernews_top WHERE type = 'top') AS t
LEFT JOIN (SELECT id, title, score FROM hackernews FINAL WHERE type = 'story' AND time >= '2024-04-01') AS s USING id
GROUP BY id ORDER BY hours_at_number_one DESC LIMIT 1000;
