-- The karma of a few well-known users, day by day. The gaps are months when nobody was recording.
SELECT toDate(update_time) AS day, id AS user, max(karma) AS karma
FROM hackernews_user_changes
WHERE id IN ('tptacek', 'jacquesm', 'dang', 'pg', 'patio11')
GROUP BY day, user ORDER BY day, user
FORMAT Chart
SETTINGS chart_x = 'day', chart_y = 'karma', chart_series = 'user';
