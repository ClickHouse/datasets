-- Stories whose title was changed after they were posted, usually by the moderators: the first and the last version.
SELECT id, argMin(title, update_time) AS first_title, argMax(title, update_time) AS last_title,
       uniqExact(title) AS versions, max(score) AS points
FROM hackernews_changes
WHERE type = 'story' AND title != ''
GROUP BY id HAVING first_title != last_title
ORDER BY points DESC LIMIT 1000;
